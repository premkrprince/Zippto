from pathlib import Path
import json

import altair as alt
import pandas as pd
import streamlit as st


ALL = "All"
FILTERS = {
    "City": ["Bengaluru", "Gurugram", "Hyderabad", "Mumbai"],
    "Hour band (IST)": ["00:00–04:00 · Night", "04:00–06:00", "06:00–22:00", "22:00–00:00"],
    "Launch week": [f"Week {week}" for week in range(1, 9)],
    "Experiment group": ["control", "free_delivery"],
}
EMPTY = dict.fromkeys(("orders", "gmv_paise", "net_revenue_units", "rider_paise", "packaging_paise",
                       "fixed_cost_units", "on_time", "customers", "repeat_customers"), 0)
GROUP_LABELS = {"control": "Control", "free_delivery": "Free delivery"}


@st.cache_data
def load_metrics():
    path = Path(__file__).with_name("metrics.json")
    return {tuple(row["filters"]): row for row in json.loads(path.read_text(encoding="utf-8"))}


def label(value):
    return GROUP_LABELS.get(value, value)


def money(value):
    if value is None:
        return "—"
    sign = "−" if value < 0 else ""
    return f"{sign}₹{abs(value):,.2f}"


def percent(numerator, denominator):
    return f"{100 * numerator / denominator:.2f}%" if denominator else "—"


def contribution(record):
    variable_cost = (record["rider_paise"] + record["packaging_paise"]) / 100
    return (record["net_revenue_units"] - record["fixed_cost_units"]) / 10_000 - variable_cost


def margin_per_order(record):
    return contribution(record) / record["orders"] if record["orders"] else None


def set_dimension(selection, dimension, value):
    return tuple(value if index == dimension else item for index, item in enumerate(selection))


def breakdown(metrics, selection, dimension):
    active = selection[dimension]
    options = FILTERS[list(FILTERS)[dimension]] if active == ALL else [active]
    return [(item, metrics.get(set_dimension(selection, dimension, item), EMPTY)) for item in options]


def main():
    st.set_page_config(page_title="Zippto Night Owl", layout="wide")
    st.title("Zippto Night Owl")
    st.caption("Delivery economics · 28 September–22 November 2026 · IST · INR")

    metrics = load_metrics()
    filter_columns = st.columns(4)
    selection = tuple(column.selectbox(name, [ALL, *options], format_func=label, key=f"filter_{i}")
                      for i, (column, (name, options)) in enumerate(zip(filter_columns, FILTERS.items())))
    record = metrics.get(selection, EMPTY)
    order_count = record["orders"]
    gmv = record["gmv_paise"] / 100

    top = st.columns(3)
    top[0].metric("Delivered orders", f"{order_count:,}", border=True)
    top[1].metric("GMV", money(gmv), border=True)
    top[2].metric("Average order value", money(gmv / order_count if order_count else None), border=True)
    bottom = st.columns(3)
    bottom[0].metric("Contribution margin / order", money(margin_per_order(record)), border=True)
    bottom[1].metric("Repeat customer rate", percent(record["repeat_customers"], record["customers"]), border=True)
    bottom[2].metric("On-time delivery", percent(record["on_time"], order_count), border=True)
    if not order_count:
        st.info("This selection has zero delivered orders. Per-order metrics need an order count.")

    st.subheader("Drill down")
    axis_column, segment_column = st.columns(2)
    dimensions = list(FILTERS)
    first = axis_column.selectbox("Break down by", dimensions, key="drill_dimension")
    first_index = dimensions.index(first)
    segments = breakdown(metrics, selection, first_index)
    chosen = segment_column.selectbox("Inspect a segment", [name for name, _ in segments], format_func=label,
                                      key=f"drill_segment_{first_index}")
    focused = set_dimension(selection, first_index, chosen)
    second = st.selectbox("Within this segment, break down by", [name for name in dimensions if name != first],
                          key=f"drill_inner_{first_index}")
    second_index = dimensions.index(second)

    chart_rows = [{"Segment": label(name), "Margin per order": margin_per_order(value), "Orders": value["orders"]}
                  for name, value in segments if value["orders"]]
    if chart_rows:
        frame = pd.DataFrame(chart_rows)
        bars = alt.Chart(frame).mark_bar(cornerRadiusEnd=4).encode(
            x=alt.X("Margin per order:Q", title="Contribution / order (INR)"),
            y=alt.Y("Segment:N", sort=[row["Segment"] for row in chart_rows], title=None),
            color=alt.condition(alt.datum["Margin per order"] < 0, alt.value("#FB8B8B"), alt.value("#48D6B4")),
            tooltip=[alt.Tooltip("Segment:N"), alt.Tooltip("Orders:Q", format=","),
                     alt.Tooltip("Margin per order:Q", format=",.2f")],
        ).properties(height=max(115, 33 * len(chart_rows)))
        st.altair_chart(bars, width="stretch")

    detail = []
    for name, value in breakdown(metrics, focused, second_index):
        count = value["orders"]
        detail.append({
            second: label(name),
            "Orders": count,
            "GMV": money(value["gmv_paise"] / 100),
            "Net revenue": money(value["net_revenue_units"] / 10_000),
            "Rider": money(value["rider_paise"] / 100),
            "Packaging": money(value["packaging_paise"] / 100),
            "Night store cost": money(value["fixed_cost_units"] / 10_000),
            "Margin / order": money(margin_per_order(value)),
            "Repeat rate": percent(value["repeat_customers"], value["customers"]),
            "On-time": percent(value["on_time"], count),
        })
    st.dataframe(detail, hide_index=True, width="stretch")

    with st.expander("Metric definitions"):
        st.markdown(
            "- **GMV** is gross basket value. AOV divides GMV by delivered orders.\n"
            "- **Repeat rate** is the share of customers with at least two deliveries in the selected slice.\n"
            "- **On-time** means actual minutes were at or below promised minutes.\n"
            "- **Margin** uses the supplied cost-sheet formula and includes the night store calendar. "
            "When filtering by experiment group, occupied store-night costs are allocated by each group's share "
            "of orders for that store-night. Idle store-night costs stay in All groups. "
            "This allocation is for the dashboard's descriptive margin. The experiment readout uses variable "
            "contribution per assigned user for the treatment comparison."
        )


if __name__ == "__main__":
    main()
