# Zippto Night Owl

**Should a grocery delivery company keep operating from midnight to 4 a.m., and does free delivery make the service more viable?**

This India AI Open Data Analyst Build project analyzes 340,249 raw order records across four cities. It uses MySQL to clean the data, answer 12 business questions, and evaluate a randomized free-delivery experiment. A public Streamlit dashboard exposes the results by city, IST hour band, launch week, and experiment group.

[Live dashboard](https://prem-zippto-night-owl.streamlit.app/) · [Final report and CFO memo](docs/zippto-night-owl-report.pdf) · [MySQL queries](sql)

![Zippto dashboard with the Night filter active and Hyderabad selected in the city drill-down](docs/images/dashboard-night.jpg)

*The Night filter shows a loss of ₹21.52 per order across all four cities. The Hyderabad drill-down shows a loss of ₹52.14 per order and the costs behind it.*

## Key findings

| Question | Finding |
|---|---|
| Did late-night delivery make money? | Night delivery lost **₹21.52 per delivered order** after overnight store costs. Daytime orders contributed **₹97.17 per delivery**. |
| Where were night economics strongest? | **Bengaluru** came closest to break-even at **−₹1.77** per night order. **Hyderabad** had the weakest result at **−₹52.14**. |
| Did free delivery work? | It increased night orders per assigned user by **14.86%** and reduced variable contribution by **₹12.48 per assigned user**. The weekly frequency lift was close to zero by week 8. |

**Recommendation.** End blanket free delivery. Test standard delivery pricing in a limited Bengaluru overnight pilot and measure full contribution and on-time delivery before expanding.

## How the analysis works

```mermaid
flowchart LR
    A[Competition dataset] --> B[MySQL cleaning and audits]
    B --> C[Business metrics and experiment]
    C --> D[Report and CFO memo]
    A --> E[Python dashboard data builder]
    E --> F[Streamlit dashboard]
    C -. Reconcile metrics .-> F
```

1. **Clean the order history.** Normalize city names and timestamps to IST, remove 3,702 duplicate copies, and exclude test orders from the delivery analysis. This leaves **316,981 clean delivered orders** across 16 weeks.
2. **Calculate contribution.** Apply the supplied revenue, rider, and packaging rules. Charge **₹2,300 per enabled store-night** using a complete store-night calendar that includes any zero-order nights.
3. **Evaluate the experiment.** Compare all assigned free-delivery and control users, including users with zero night orders. Check assignment balance, estimate confidence intervals, and measure how the effect changed by week.
4. **Publish the results.** The report pairs each business answer with its SQL. The dashboard provides six metrics, four filters, and a two-level drill-down.

## Bonus analyses

- **Daytime ordering.** Early night users placed **2.59** later daytime orders per customer, versus **3.31** for early day-only users. Customers chose when to order, so this comparison is descriptive. [Cohort SQL](sql/10_bonus_daytime_ordering.sql)
- **Four-week forecast.** A fixed 28-night average projected **3,570 delivered night orders per week** over the four weeks following the dataset cutoff. The 14-night holdout error was **17.09 orders per night** on average. [Forecast SQL](sql/11_bonus_night_demand_forecast.sql)
- **Ask the Data.** Ask “What was Hyderabad night margin?” in the dashboard. The rule-based lookup returns **−₹52.14 per delivered order**, with the applied filters, metric definition, and source.

## Run locally

The dashboard runs from the aggregate data in this repository.

```bash
python -m pip install -r requirements.txt
python -m streamlit run dashboard/app.py
```

To reproduce the analysis, use **MySQL 8** and the original competition dataset v1.1. Start with [the orders import](sql/01_import_orders.sql), then run the remaining SQL files in numeric order. Load `experiment_assignment.csv` as directed in [script 08](sql/08_experiment_Q12.sql). Run each script that uses temporary tables in a single database session.

To rebuild dashboard aggregates, place `orders.csv`, `stores.csv`, `experiment_assignment.csv`, `cost_rider_by_hour.csv`, and `cost_sheet.json` in the project root and run:

```bash
python dashboard/build_data.py
```

## Data limitation

The refund audit found no matching original delivery IDs. Refund metrics use each refund record's own city and IST timestamp, so Q9 measures refund value recorded in the same time band as delivered GMV. [Debugging notes](docs/debugging.md)
