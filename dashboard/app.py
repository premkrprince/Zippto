from pathlib import Path
import json
import re

import altair as alt
import pandas as pd
import streamlit as st


ALL = "All"
FILTERS = {
    "City": ["Bengaluru", "Gurugram", "Hyderabad", "Mumbai"],
    "Hour band (IST)": ["00:00–04:00 · Night", "04:00–06:00", "06:00–22:00", "22:00–00:00", "Day"],
    "Launch week": [f"Week {week}" for week in range(1, 9)],
    "Experiment group": ["control", "free_delivery"],
}
EMPTY = dict.fromkeys(("orders", "gmv_paise", "net_revenue_units", "rider_paise", "packaging_paise",
                       "fixed_cost_units", "on_time", "customers", "repeat_customers"), 0)
GROUP_LABELS = {"control": "Control", "free_delivery": "Free delivery"}
METRIC_DEFINITIONS = {
    "Delivered orders": "Count of clean delivered orders.",
    "GMV": "Sum of gross basket values for delivered orders.",
    "Average order value": "Gross basket GMV divided by delivered orders.",
    "Contribution margin / order": "Net revenue less rider, packaging and applicable night-store costs, divided by delivered orders.",
    "Repeat customer rate": "Share of customers in the slice who had at least two deliveries in that slice.",
    "On-time delivery": "Share of deliveries completed within the promised minutes.",
}
METRIC_PATTERNS = {
    "Contribution margin / order": r"(?:contribution )?margin(?:\s*/\s*order| per order)?",
    "Average order value": r"average (?:order|basket) value|aov",
    "Repeat customer rate": r"repeat(?: customer)? rate",
    "On-time delivery": r"on[- ]time(?: delivery)?(?: rate| percentage)?",
    "GMV": r"gmv|gross (?:merchandise|basket) value",
    "Delivered orders": r"(?:total |delivered )?orders?",
}
CHAT_FILTER_PATTERNS = (
    {city: city.lower() for city in FILTERS["City"]} | {"Bengaluru": r"bengaluru|bangalore", "Gurugram": r"gurugram|gurgaon"},
    dict(zip(FILTERS["Hour band (IST)"], (
        r"night|00:00\s*(?:-|to)\s*04:00",
        r"04:00\s*(?:-|to)\s*06:00",
        r"06:00\s*(?:-|to)\s*22:00",
        r"22:00\s*(?:-|to)\s*00:00",
        r"day|daytime",
    ))),
    {week: rf"week\s*{week.split()[1]}" for week in FILTERS["Launch week"]},
    {"control": r"control(?: group)?", "free_delivery": r"free[-_ ]delivery(?: group)?"},
)
CHAT_FILLER = set("""
    a an and are at bata batao can city do during for group how i in is ka ke ki kitna kitne
    me mein many much of please show tell tha the there thi time to was were what you ist
""".split())
CHAT_EXAMPLES = (
    "What was Hyderabad night margin?",
    "How many Bengaluru night orders in week 1 for control?",
    "What were GMV and AOV in Mumbai?",
)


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


def metric_values(record):
    orders = record["orders"]
    gmv = record["gmv_paise"] / 100
    return {
        "Delivered orders": f"{orders:,}",
        "GMV": money(gmv),
        "Average order value": money(gmv / orders if orders else None),
        "Contribution margin / order": money(margin_per_order(record)),
        "Repeat customer rate": percent(record["repeat_customers"], record["customers"]),
        "On-time delivery": percent(record["on_time"], orders),
    }


def extract_terms(question, patterns):
    found = []
    for name, pattern in patterns.items():
        question, count = re.subn(rf"(?<!\w)(?:{pattern})(?!\w)", " ", question)
        if count:
            found.append(name)
    return found, question


def parse_data_question(question, dashboard_selection):
    remaining = question.lower().translate(str.maketrans({"–": "-", "—": "-", "−": "-"}))
    requested, remaining = extract_terms(remaining, METRIC_PATTERNS)
    selection = list(dashboard_selection)
    for index, patterns in enumerate(CHAT_FILTER_PATTERNS):
        matches, remaining = extract_terms(remaining, patterns)
        if len(matches) > 1:
            raise ValueError(f"Ask about one {list(FILTERS)[index].lower()} at a time.")
        if matches:
            selection[index] = matches[0]

    unsupported = re.findall(r"[\w:]+|[+/*=<>%-]", remaining)
    if not requested or any(word not in CHAT_FILLER for word in unsupported if word != "%"):
        raise ValueError(
            "I can look up delivered orders, GMV, AOV, margin per order, repeat rate and on-time delivery. "
            "Use the four dashboard filters or name one value per filter in your question."
        )
    return requested, tuple(selection)


def render_ask_data(metrics, dashboard_selection):
    with st.expander("Ask the data", expanded=True):
        st.caption("Ask for a dashboard metric. Filters named in the question override the dashboard filters.")
        st.caption("Try " + "  ·  ".join(CHAT_EXAMPLES))
        conversation = st.container()
        question = st.chat_input("Ask about Zippto’s verified metrics", max_chars=240, key="ask_zippto")
        if question:
            st.session_state["last_data_question"] = (question, dashboard_selection)
        if "last_data_question" not in st.session_state:
            return
        question, original_selection = st.session_state["last_data_question"]
        with conversation:
            with st.chat_message("user"):
                st.text(question)
            with st.chat_message("assistant"):
                try:
                    requested, selection = parse_data_question(question, original_selection)
                except ValueError as error:
                    st.info(str(error))
                    return

                record = metrics.get(selection, EMPTY)
                values = metric_values(record)
                st.caption(" · ".join(f"{name}: {label(value)}" for name, value in zip(FILTERS, selection)))
                if record["orders"] == 0:
                    st.info("This slice has zero delivered orders. Rates and per-order metrics are unavailable.")
                for name in requested:
                    st.markdown(f"**{name}: {values[name]}**  \n{METRIC_DEFINITIONS[name]}")
                if "Contribution margin / order" in requested and selection[3] != ALL:
                    st.caption("For group filters, the dashboard allocates occupied store-night costs by order share.")
                st.caption("[Source: verified dashboard aggregates](https://github.com/premkrprince/Zippto/blob/main/dashboard/metrics.json)")


def set_dimension(selection, dimension, value):
    return tuple(value if index == dimension else item for index, item in enumerate(selection))


def breakdown(metrics, selection, dimension):
    active = selection[dimension]
    options = FILTERS[list(FILTERS)[dimension]] if active == ALL else [active]
    if dimension == 1 and active == ALL:
        options = [band for band in options if band != "Day"]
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
    metric_columns = [*st.columns(3), *st.columns(3)]
    for column, (name, value) in zip(metric_columns, metric_values(record).items()):
        column.metric(name, value, border=True)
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
    render_ask_data(metrics, selection)


if __name__ == "__main__":
    main()
