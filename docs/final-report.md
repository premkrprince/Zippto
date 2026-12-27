# Zippto Night Owl

Late-night delivery economics and the free-delivery experiment

India AI Open · Data Analyst Build · 28 September–22 November 2026 (IST)

[Live dashboard](https://prem-zippto-night-owl.streamlit.app/) · [SQL files](../sql) · [Debugging notes](debugging.md)

## CFO memo

**Decision.** End the blanket free-delivery offer. Keep Bengaluru in a limited overnight pilot with standard delivery pricing and a randomized holdout. Test reduced overnight coverage in Hyderabad and Gurugram. Defer expansion in Mumbai until a coverage or pricing test shows positive contribution.

1. **Overnight delivery lost ₹631,513.43 in contribution.** Its 29,343 orders earned ₹1,429,286.57 before the overnight store charge. The ₹2,060,800 store charge took the result to **−₹21.52 per order**. Day contribution was **₹97.17 per order** under the supplied cost model.
2. **The city economics favor a focused pilot.** Bengaluru was closest to break-even at **−₹1.77 per night order**. Mumbai was at **−₹9.41**, Gurugram at **−₹50.65** and Hyderabad at **−₹52.14**. Each city incurred ₹515,200 for overnight stores. At Bengaluru’s observed contribution before store costs per order, break-even would require roughly **10,431 night orders** over the same eight weeks, about **361 more** than observed. This assumes unchanged order mix, variable costs and store coverage.
3. **The free offer raised order frequency and reduced contribution.** Night orders per assigned user rose **14.8550%**, while variable contribution fell **₹12.48 per assigned user** (95% CI **−₹14.16 to −₹10.80**). The weekly frequency lift fell from **36.57%** in week 1 to **−0.03%** in week 8. The week 8 confidence interval included zero.

**Risks and decision gate.** Reducing coverage could shift orders to other stores or hours and worsen delivery times. Refunds cannot be attributed to original deliveries with the supplied IDs. Repeat ordering is descriptive and does not establish that overnight service built a habit. Use a randomized pricing holdout and a staged coverage test to track total night contribution after store costs, order volume and on-time delivery. Expand only after the pilot sustains nonnegative contribution across multiple weeks without degrading on-time delivery against the comparison group.

---

## Answers and queries

Night is `00:00 ≤ order time < 04:00` IST. Post-launch starts at midnight IST on **28 September 2026**. The last observed date is **22 November 2026**. Order metrics use deduplicated, non-test delivered orders. Q1 spans all 16 weeks, Q10 and Q11 audit the source, and Q12 uses every assigned customer. Amounts are INR and ratios are rounded for display.

| Q | Business question | Verified answer | SQL |
|---|---|---|---|
| 1 | Clean delivered orders, all 16 weeks | **316,981** | [Q1](#q1-sql) |
| 2 | Net GMV by city, ranked | **1. Bengaluru ₹32,119,888.75** · **2. Mumbai ₹29,161,024.59** · **3. Gurugram ₹17,013,914.02** · **4. Hyderabad ₹16,812,980.89** | [Q2](#q2-sql) |
| 3 | Night share of post-launch orders | **16.89%** (29,343 ÷ 173,726) | [Q3](#q3-sql) |
| 4 | Average gross basket value | **Day ₹575.30 · Night ₹475.08** | [Q4 and Q5](#q4-and-q5-sql) |
| 5 | Delivered within the promised minutes | **Day 66.58%** (96,136 ÷ 144,383) · **Night 80.31%** (23,566 ÷ 29,343) | [Q4 and Q5](#q4-and-q5-sql) |
| 6 | Contribution per order after applicable night-store costs | **Day ₹97.17 · Night −₹21.52** | [Q6](#q6-sql) |
| 7 | Weakest city by night contribution per order | **Hyderabad −₹52.14** across 5,061 orders | [Q7](#q7-sql) |
| 8 | Repeat rate among night customers | **85.72%** (7,687 of 8,968 customers ordered twice or more at night) | [Q8](#q8-sql) |
| 9 | Recorded refunded GMV as a share of delivered GMV | **Day 1.66%** (₹1,378,884.67 ÷ ₹83,063,651.18) · **Night 3.71%** (₹517,112.52 ÷ ₹13,940,154.26) | [Q9](#q9-sql) |
| 10 | Duplicate copies removed | **3,702** (340,249 raw − 336,547 deduplicated rows) | [Q10](#q10-sql) |
| 11 | Raw UTC-stamped rows | **102,224**, counted before deduplication | [Q11](#q11-sql) |
| 12 | Night orders per assigned user and relative lift | **Control 0.650129** (13,589 ÷ 20,902) · **Free delivery 0.746706** (15,754 ÷ 21,098) · **+14.8550%** relative lift | [Q12](#q12-sql) |

### Data-quality audit

| Issue | Before | Rule and outcome |
|---|---:|---|
| City spelling, spacing and case | 102,359 raw city strings differed from their canonical label | Trim and map aliases to four canonical cities. Zero unmapped rows. |
| Mixed clock conventions | 102,224 UTC rows and 238,025 already in IST | Add 330 minutes to UTC values before any date or hour calculation. Zero unparsed rows. |
| Duplicate copies | 340,249 normalized rows | Compare normalized order details with status retained. 336,547 remain, with zero repeated order ID/status groups. |
| Test orders | 917 raw test rows, 900 after deduplication | Filter out the 900 test records after deduplication. Of the 317,851 deduplicated delivered rows, 870 were tests. |
| Negative refund rows | 10,005 distinct non-test refund IDs, zero linked delivery IDs | Keep refund events separately and use their recorded city and IST time for Q2 and Q9. There were 5,710 post-launch refund rows, all negative (4,225 day and 1,485 night). |
| Delivery status and durations | Deduplicated events included 8,691 cancellations, plus the 10,005 refunds | Use the 316,981 non-test deliveries for order metrics. Parse promised and actual minutes as decimals before comparison. |

**Refund limitation for Q2 and Q9.** The brief describes an order ID link. The [linkage audit](../sql/05_refund_audit_Q2_9.sql) found zero matches to non-test deliveries. Q2 subtracts recorded refund amounts by city. Q9 divides refunds recorded in each IST band by delivered GMV in that band. This is a time-banded refund value ratio. The original deliveries’ time bands are unavailable.

### Unit economics by city and IST hour band

The cost sheet defines net revenue as `22% × (gross basket GMV − discount) + delivery fee`. Deduct the hourly rider cost (₹58 overnight, ₹42 in the shoulder hours, ₹34 from 06:00 to 22:00) and ₹7 packaging per order. Subtract the full night-store charge from the night contribution. Refund value is reported in Q2 and Q9 under the separate refund rule.

| Contribution bridge (INR) | Day | Night |
|---|---:|---:|
| Gross basket GMV | 83,063,651.18 | 13,940,154.26 |
| Net revenue under the cost sheet | 20,067,264.76 | 3,336,581.57 |
| Rider cost | 5,026,270.00 | 1,701,894.00 |
| Packaging | 1,010,681.00 | 205,401.00 |
| Contribution before night-store cost | 14,030,313.76 | 1,429,286.57 |
| Overnight store cost | 0.00 | 2,060,800.00 |
| Total contribution | 14,030,313.76 | −631,513.43 |
| Delivered orders | 144,383 | 29,343 |
| **Contribution per order** | **97.17** | **−21.52** |

The store-night calendar crosses **16 enabled stores × 56 nights = 896 store-nights**, each charged **₹2,300**. A left join keeps the charge even when a store-night has zero orders. The audit found **zero** empty store-nights in this dataset. Overall margin divides total contribution by total orders, which weights cities by volume.

| City | 00:00–04:00 | 04:00–06:00 | 06:00–22:00 | 22:00–00:00 |
|---|---:|---:|---:|---:|
| Bengaluru | −₹1.77 | — | ₹97.91 | ₹88.85 |
| Gurugram | −₹50.65 | — | ₹98.46 | ₹90.26 |
| Hyderabad | −₹52.14 | — | ₹97.78 | ₹91.37 |
| Mumbai | −₹9.41 | — | ₹97.91 | ₹90.41 |

An em dash indicates zero delivered orders in that band. The hour-band split uses the [dashboard’s aggregate data](../dashboard/metrics.json), cross-checked against the cost rules in [the Q6/Q7 SQL](../sql/07_margin_Q6_7.sql).

### Experiment readout

**Assignment and denominators.** The experiment assigned 42,000 users on launch day. The arm sizes were 20,902 control and 21,098 free delivery. A sample-ratio check against 50/50 gives χ² = 0.9147 (p = 0.339). Pre-launch orders per assigned user averaged 3.4141 in control and 3.4076 in free delivery (standardized mean difference −0.0021). Pre-launch GMV per user averaged ₹1,972.91 and ₹1,961.78 (standardized difference −0.0061). These checks found little evidence of imbalance on the measured variables. Q12 includes 16,476 control and 16,556 free-delivery users with zero night orders.

| Outcome | Control | Free delivery | Free minus control (95% CI) | Approx. p |
|---|---:|---:|---:|---:|
| At least one night order | 21.18% | 21.53% | +0.35 percentage points (−0.43 to +1.14) | 0.377 |
| Night orders per assigned user | 0.650129 | 0.746706 | +0.096577 (+0.066960 to +0.126193) | <0.001 |
| Night AOV | ₹474.54 | ₹475.54 | +₹0.99 (−₹4.21 to +₹6.19) | 0.708 |
| Variable night contribution per assigned user | ₹40.30 | ₹27.82 | −₹12.48 (−₹14.16 to −₹10.80) | <0.001 |

Intervals use a normal approximation at the assigned-user level. AOV divides each arm’s total GMV by its orders, with uncertainty clustered by customer using the delta method. Its denominator is affected by treatment, so interpret it as a basket-mix comparison. The arm contribution comparison uses variable costs. The shared store-night charge is fully included in Q6 and has no direct assignment to either arm for the experiment.

| Launch week | Control orders per user | Free orders per user | Relative lift | Absolute difference (95% CI) |
|---|---:|---:|---:|---:|
| 1 | 0.079370 | 0.108399 | +36.57% | +0.029029 (+0.022236 to +0.035821) |
| 2 | 0.078892 | 0.100341 | +27.19% | +0.021449 (+0.014909 to +0.027990) |
| 3 | 0.085111 | 0.095364 | +12.05% | +0.010253 (+0.003652 to +0.016854) |
| 4 | 0.079035 | 0.090435 | +14.42% | +0.011400 (+0.005114 to +0.017685) |
| 5 | 0.080136 | 0.088302 | +10.19% | +0.008166 (+0.001854 to +0.014479) |
| 6 | 0.081475 | 0.091667 | +12.51% | +0.010192 (+0.003811 to +0.016573) |
| 7 | 0.081858 | 0.087970 | +7.47% | +0.006112 (−0.000306 to +0.012530) |
| 8 | 0.084250 | 0.084226 | −0.03% | −0.000024 (−0.006317 to +0.006268) |

The free-delivery advantage in weeks 7–8 fell by **0.022195 weekly orders per assigned user** versus weeks 1–2 (95% CI −0.027894 to −0.016496, p < 0.001). That pattern is consistent with a novelty effect. The weekly intervals are pointwise and the pattern alone cannot identify why the effect faded. Shared rider and store capacity could also affect how the result generalizes to a full rollout. See the [full experiment SQL](../sql/09_experiment_readout_Q12.sql).

### Dashboard

The [live dashboard](https://prem-zippto-night-owl.streamlit.app/) displays delivered orders, GMV, AOV, contribution per order, repeat rate and on-time delivery. Filters cover city, IST hour band, launch week and experiment group. The drill-down chart shows the first selected dimension. The detail table breaks down the selected segment by a second dimension and shows its cost components. To reproduce the night headline, select Night and leave the other filters on All. Then select Hyderabad to reproduce Q7. Under an experiment-group filter the dashboard allocates occupied store-night costs by that group’s order share. Its descriptive margin serves a different purpose from the experiment’s variable contribution per assigned user.

### AI judgment

**Where it helped.** AI helped write MySQL queries, explain denominators, and diagnose Workbench errors. When MySQL returned Error 1137 on a temporary-table self-join, the experiment query was revised to use window functions to attach control estimates.

**How it was checked.** Orders with different raw timestamp formats were compared after IST conversion. The reported counts and financial calculations were recomputed from the source CSVs with an independent Python pass. Post-launch orders, GMV, on-time counts and margin components were reconciled with the deployed dashboard’s aggregate data. The refund join was explicitly audited before Q2 and Q9 were reported.

**Where AI was wrong.** The initial CSV cross-check tried to read delivered minutes as integer text and failed on `9.0`. Delivery duration was corrected to decimal before evaluating actual minutes ≤ promised minutes. The final SQL uses decimal casts for both fields. This prevents a formatting assumption from invalidating Q5.

## SQL appendix

These are the result-producing MySQL 8 statements from the linked source files. Before running them, load the source orders and experiment assignment using the repo’s import instructions. Run [cleaning](../sql/02_clean_orders_Q1_10_11.sql), [launch window](../sql/03_since_launch.sql), [margin views](../sql/07_margin_Q6_7.sql) and [the experiment user view](../sql/08_experiment_Q12.sql) in order. The raw dataset README is supplied with the competition files.

### Q1 SQL

[Source query](../sql/02_clean_orders_Q1_10_11.sql#L98)

```sql
SELECT COUNT(*) AS clean_delivered_orders
FROM zippto_night_owl.orders_delivered_clean;
```

### Q2 SQL

[Source query](../sql/06_refund_metrics_Q2_9.sql#L5)

```sql
WITH delivered_by_city AS (
    SELECT
        city_clean,
        SUM(CAST(gmv AS DECIMAL(12, 2))) AS delivered_gmv_inr
    FROM zippto_night_owl.orders_since_launch
    GROUP BY city_clean
), refunds_by_city AS (
    SELECT
        city_clean,
        -SUM(CAST(gmv AS DECIMAL(12, 2))) AS refunded_gmv_inr
    FROM zippto_night_owl.orders_deduped
    WHERE status = 'REFUNDED'
      AND is_test = 'False'
      AND timestamp_ist >= '2026-09-28 00:00:00'
    GROUP BY city_clean
), city_net_gmv AS (
    SELECT
        d.city_clean,
        d.delivered_gmv_inr,
        COALESCE(r.refunded_gmv_inr, 0) AS refunded_gmv_inr,
        d.delivered_gmv_inr - COALESCE(r.refunded_gmv_inr, 0) AS net_gmv_inr
    FROM delivered_by_city AS d
    LEFT JOIN refunds_by_city AS r ON r.city_clean = d.city_clean
)
SELECT
    RANK() OVER (ORDER BY net_gmv_inr DESC) AS city_rank,
    city_clean,
    delivered_gmv_inr,
    refunded_gmv_inr,
    net_gmv_inr
FROM city_net_gmv
ORDER BY city_rank, city_clean;
```

### Q3 SQL

[Source query](../sql/04_order_metrics_Q3_4_5_8.sql#L2)

```sql
SELECT
    SUM(day_part = 'Night') AS night_orders,
    COUNT(*) AS total_orders,
    ROUND(100.0 * SUM(day_part = 'Night') / NULLIF(COUNT(*), 0), 2) AS night_share_pct
FROM zippto_night_owl.orders_since_launch;
```

### Q4 and Q5 SQL

[Source query](../sql/04_order_metrics_Q3_4_5_8.sql#L10)

```sql
SELECT
    day_part,
    COUNT(*) AS delivered_orders,
    ROUND(AVG(CAST(gmv AS DECIMAL(12, 2))), 2) AS average_order_value_inr,
    SUM(CAST(delivered_minutes AS DECIMAL(8, 2))
        <= CAST(promised_minutes AS DECIMAL(8, 2))) AS on_time_orders,
    ROUND(
        100.0 * SUM(CAST(delivered_minutes AS DECIMAL(8, 2))
            <= CAST(promised_minutes AS DECIMAL(8, 2))) / NULLIF(COUNT(*), 0),
        2
    ) AS on_time_pct
FROM zippto_night_owl.orders_since_launch
GROUP BY day_part
ORDER BY day_part;
```

### Q6 SQL

[Source query](../sql/07_margin_Q6_7.sql#L113)

```sql
SELECT
    day_part,
    SUM(delivered_orders) AS delivered_orders,
    ROUND(SUM(before_store_cost_inr), 2) AS before_store_cost_inr,
    SUM(fixed_store_cost_inr) AS fixed_store_cost_inr,
    ROUND(SUM(total_contribution_inr), 2) AS total_contribution_inr,
    ROUND(SUM(total_contribution_inr) / NULLIF(SUM(delivered_orders), 0), 2)
        AS contribution_margin_per_order_inr
FROM zippto_night_owl.margin_by_city_day_part
GROUP BY day_part
ORDER BY day_part;
```

### Q7 SQL

[Source query](../sql/07_margin_Q6_7.sql#L126)

```sql
SELECT
    city_clean,
    delivered_orders,
    fixed_store_cost_inr,
    ROUND(total_contribution_inr, 2) AS total_contribution_inr,
    ROUND(total_contribution_inr / NULLIF(delivered_orders, 0), 2)
        AS contribution_margin_per_order_inr
FROM zippto_night_owl.margin_by_city_day_part
WHERE day_part = 'Night' AND delivered_orders > 0
ORDER BY total_contribution_inr / delivered_orders, city_clean;
```

### Q8 SQL

[Source query](../sql/04_order_metrics_Q3_4_5_8.sql#L26)

```sql
WITH night_orders_by_customer AS (
    SELECT customer_id, COUNT(*) AS night_orders
    FROM zippto_night_owl.orders_since_launch
    WHERE day_part = 'Night'
    GROUP BY customer_id
)
SELECT
    SUM(night_orders >= 2) AS repeat_night_customers,
    COUNT(*) AS night_customers,
    ROUND(100.0 * SUM(night_orders >= 2) / NULLIF(COUNT(*), 0), 2) AS night_repeat_pct
FROM night_orders_by_customer;
```

### Q9 SQL

[Source query](../sql/06_refund_metrics_Q2_9.sql#L40)

```sql
WITH delivered_by_band AS (
    SELECT
        day_part,
        SUM(CAST(gmv AS DECIMAL(12, 2))) AS delivered_gmv_inr
    FROM zippto_night_owl.orders_since_launch
    GROUP BY day_part
), refunds_by_band AS (
    SELECT
        CASE WHEN HOUR(timestamp_ist) < 4 THEN 'Night' ELSE 'Day' END AS day_part,
        -SUM(CAST(gmv AS DECIMAL(12, 2))) AS refunded_gmv_inr
    FROM zippto_night_owl.orders_deduped
    WHERE status = 'REFUNDED'
      AND is_test = 'False'
      AND timestamp_ist >= '2026-09-28 00:00:00'
    GROUP BY day_part
)
SELECT
    d.day_part,
    d.delivered_gmv_inr,
    COALESCE(r.refunded_gmv_inr, 0) AS refunded_gmv_inr,
    ROUND(
        100.0 * COALESCE(r.refunded_gmv_inr, 0) / NULLIF(d.delivered_gmv_inr, 0),
        2
    ) AS refund_rate_pct
FROM delivered_by_band AS d
LEFT JOIN refunds_by_band AS r ON r.day_part = d.day_part
ORDER BY d.day_part;
```

### Q10 SQL

[Source query](../sql/02_clean_orders_Q1_10_11.sql#L62)

```sql
SELECT
    before_clean.rows_before,
    after_clean.rows_after,
    before_clean.rows_before - after_clean.rows_after AS duplicates_removed
FROM (
    SELECT COUNT(*) AS rows_before
    FROM zippto_night_owl.orders_normalized
) AS before_clean
CROSS JOIN (
    SELECT COUNT(*) AS rows_after
    FROM zippto_night_owl.orders_deduped
) AS after_clean;
```

### Q11 SQL

[Source query](../sql/02_clean_orders_Q1_10_11.sql#L38)

```sql
SELECT COUNT(*) AS raw_utc_rows
FROM zippto_night_owl.orders_raw
WHERE RIGHT(created_at, 1) = 'Z';
```

### Q12 SQL

[Source query](../sql/08_experiment_Q12.sql#L43)

```sql
WITH group_stats AS (
    SELECT
        experiment_group,
        COUNT(*) AS assigned_users,
        SUM(night_orders = 0) AS zero_night_order_users,
        SUM(night_orders) AS night_orders,
        CAST(SUM(night_orders) AS DECIMAL(20, 8)) / COUNT(*) AS orders_per_user
    FROM zippto_night_owl.experiment_night_orders_by_user
    GROUP BY experiment_group
), group_comparison AS (
    SELECT
        group_stats.*,
        MAX(CASE WHEN experiment_group = 'control' THEN orders_per_user END)
            OVER () AS control_orders_per_user
    FROM group_stats
)
SELECT
    experiment_group,
    assigned_users,
    zero_night_order_users,
    night_orders,
    ROUND(orders_per_user, 6) AS night_orders_per_assigned_user,
    CASE WHEN experiment_group = 'free_delivery' THEN
        ROUND(100.0 * (orders_per_user / NULLIF(control_orders_per_user, 0) - 1), 4)
    END AS lift_vs_control_pct
FROM group_comparison
ORDER BY experiment_group;
```

## Bonus analyses

### 1. Do early night users order more in the daytime?

Among **24,015** customers with a delivered order in launch weeks 1–2 (28 Sep–11 Oct 2026 IST), `night_user` had at least one night order and `day_only` had daytime orders only. The cohort audit found one row per active customer and zero invalid labels. Outcomes count daytime deliveries in weeks 3–8 (12 Oct–22 Nov), with zero-order customers retained in each denominator.

| Early cohort | Customers | Later day orders | Zero later day orders | Day orders per customer | Any later day order |
|---|---:|---:|---:|---:|---:|
| Day only | 18,782 | 62,169 | 2,060 | 3.3100 | 89.03% |
| Night user | 5,233 | 13,566 | 975 | 2.5924 | 81.37% |

Early night users placed **21.7% fewer** later daytime orders per customer than early day-only users. Customers chose when to order, so the comparison describes customer behavior. It cannot establish whether using night delivery changed daytime ordering. [Cohort SQL](../sql/10_bonus_daytime_ordering.sql)

### 2. Four-week night demand forecast

The daily series contains **29,343** delivered night orders across **56 nights** and four cities, from 28 Sep to 22 Nov 2026 IST. It counts deliveries placed from midnight until 04:00 IST, using a date calendar to retain zero-order nights.

Both models trained on **12 Oct–8 Nov** and predicted **9–22 Nov** without using actual orders from those 14 nights. The simpler model had the lower error.

| Model | Mean absolute error per night | Weighted absolute percentage error | Mean forecast bias per night |
|---|---:|---:|---:|
| Flat 28-night average | **17.09 orders** | **3.37%** | +11.29 orders |
| Average of the four matching weekdays | 18.29 orders | 3.60% | +11.29 orders |

Refitting the selected model on **26 Oct–22 Nov** gives **14,280 ÷ 28 = 510 orders per night**. A seven-night week therefore projects to **3,570 orders**.

| Forecast week (IST) | Delivered night orders |
|---|---:|
| 23–29 Nov 2026 | 3,570 |
| 30 Nov–6 Dec 2026 | 3,570 |
| 7–13 Dec 2026 | 3,570 |
| 14–20 Dec 2026 | 3,570 |
| **Total** | **14,280** |

This forecast is relative to the dataset cutoff on 22 Nov. It assumes comparable coverage and pricing. The backtest covers two weeks, and both models overpredicted on average. The four-week forecast is a planning estimate for delivered volume, with no holiday, trend or policy adjustments. [Forecast SQL](../sql/11_bonus_night_demand_forecast.sql)

### 3. Ask the data

The dashboard chat looks up its six verified metrics. City, IST time band, launch week and experiment group named in a question override the corresponding page filters. Each answer displays its filters, metric definition and data source.

**Example.** “What was Hyderabad night margin?” returns **−₹52.14 per delivered order**. Questions outside the supported metrics and filters receive guidance on what to ask. [Open the live dashboard](https://prem-zippto-night-owl.streamlit.app/)
