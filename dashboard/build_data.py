"""Build deployment-safe filter totals from the local competition CSV and cost files."""

import csv
import json
from collections import Counter, defaultdict
from dataclasses import asdict, dataclass
from datetime import date, datetime, timedelta
from decimal import Decimal
from itertools import product
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
LAUNCH = date(2026, 9, 28)
LAST_NIGHT = date(2026, 11, 22)
NIGHT = "00:00–04:00 · Night"
DAY = "Day"
BANDS = (NIGHT, "04:00–06:00", "06:00–22:00", "22:00–00:00")
ALL = "All"
CITIES = {
    "bengaluru": "Bengaluru", "bangalore": "Bengaluru", "blr": "Bengaluru",
    "gurugram": "Gurugram", "gurgaon": "Gurugram",
    "hyderabad": "Hyderabad", "hyd": "Hyderabad",
    "mumbai": "Mumbai", "bombay": "Mumbai",
}


@dataclass
class Totals:
    orders: int = 0
    gmv_paise: int = 0
    net_revenue_units: int = 0
    rider_paise: int = 0
    packaging_paise: int = 0
    fixed_cost_units: int = 0
    on_time: int = 0


def rows(filename):
    with (ROOT / filename).open(encoding="utf-8", newline="") as file:
        yield from csv.DictReader(file)


def to_paise(value):
    return int(Decimal(value) * 100)


def hour_band(hour):
    if hour < 4:
        return NIGHT
    if hour < 6:
        return BANDS[1]
    if hour < 22:
        return BANDS[2]
    return BANDS[3]


def filter_keys(city, band, week, group):
    group_options = (ALL, group) if group is not None else (ALL,)
    band_options = (ALL, band) if band == NIGHT else (ALL, DAY, band)
    return product((ALL, city), band_options, (ALL, week), group_options)


def launch_week(day):
    return f"Week {(day - LAUNCH).days // 7 + 1}"


def main():
    with (ROOT / "cost_sheet.json").open(encoding="utf-8") as file:
        costs = json.load(file, parse_float=Decimal)
    rider = {int(row["hour"]): to_paise(row["rider_cost_per_order"])
             for row in rows("cost_rider_by_hour.csv")}
    packaging = to_paise(costs["packaging_cost_per_order"])
    fixed = to_paise(costs["night_store_cost_per_store_per_night_inr"]) * 100
    goods_margin = int(costs["gross_margin_on_goods"] * 100)
    stores = {row["store_id"]: row for row in rows("stores.csv")}
    assignments = {row["customer_id"]: row["experiment_group"]
                   for row in rows("experiment_assignment.csv")}
    totals = defaultdict(Totals)
    customers = defaultdict(Counter)
    night_counts = defaultdict(Counter)
    seen = {}

    for row in rows("orders.csv"):
        if row["status"] != "DELIVERED" or row["is_test"] != "False":
            continue
        raw_time = row["created_at"]
        stamp = datetime.fromisoformat(raw_time.removesuffix("Z"))
        if raw_time.endswith("Z"):
            stamp += timedelta(minutes=330)
        day = stamp.date()
        city = CITIES[row["city"].strip().lower()]
        customer = row["customer_id"]
        store = row["store_id"]
        gmv = to_paise(row["gmv"])
        discount = to_paise(row["discount"])
        fee = to_paise(row["delivery_fee"])
        promised = Decimal(row["promised_minutes"])
        delivered = Decimal(row["delivered_minutes"])
        order = (stamp, city, customer, store, gmv, discount, fee, promised, delivered)
        order_id = row["order_id"]
        if order_id in seen:
            if seen[order_id] != order:
                raise ValueError(f"Conflicting clean delivery for {order_id}")
            continue
        seen[order_id] = order
        if day < LAUNCH:
            continue
        if day > LAST_NIGHT or stores[store]["city"] != city:
            raise ValueError(f"Order outside the verified store/date coverage: {order_id}")
        band = hour_band(stamp.hour)
        week = launch_week(day)
        group = assignments[customer]
        net_revenue = goods_margin * (gmv - discount) + 100 * fee
        for key in filter_keys(city, band, week, group):
            record = totals[key]
            record.orders += 1
            record.gmv_paise += gmv
            record.net_revenue_units += net_revenue
            record.rider_paise += rider[stamp.hour]
            record.packaging_paise += packaging
            record.on_time += delivered <= promised
            customers[key][customer] += 1
        if band == NIGHT:
            if stores[store]["night_enabled"] != "True":
                raise ValueError(f"Night delivery at a disabled store: {order_id}")
            night_counts[store, day][group] += 1

    # Attribute an occupied store-night's cost by each arm's share of deliveries.
    # A zero-order night's full charge still belongs to its city, week and Night.
    # That idle charge stays at All groups because no arm placed an order.
    for store, details in stores.items():
        if details["night_enabled"] != "True":
            continue
        for offset in range((LAST_NIGHT - LAUNCH).days + 1):
            day = LAUNCH + timedelta(days=offset)
            group_counts = night_counts[store, day]
            volume = sum(group_counts.values())
            if not volume:
                for key in filter_keys(details["city"], NIGHT, launch_week(day), None):
                    totals[key].fixed_cost_units += fixed
                continue
            remaining = fixed
            groups = sorted(group_counts)
            for index, group in enumerate(groups):
                share = fixed * group_counts[group] // volume if index < len(groups) - 1 else remaining
                remaining -= share
                for key in filter_keys(details["city"], NIGHT, launch_week(day), group):
                    totals[key].fixed_cost_units += share

    metrics = []
    for key, record in sorted(totals.items()):
        customer_counts = customers[key]
        metrics.append({
            "filters": key,
            **asdict(record),
            "customers": len(customer_counts),
            "repeat_customers": sum(count >= 2 for count in customer_counts.values()),
        })
    destination = ROOT / "dashboard" / "metrics.json"
    destination.write_text(json.dumps(metrics, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"Wrote {len(metrics)} aggregate selections to {destination.name}.")


if __name__ == "__main__":
    main()
