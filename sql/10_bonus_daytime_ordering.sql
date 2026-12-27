-- Bonus 1. Compare later daytime ordering among customers active in weeks 1–2.
-- Run all statements in the same MySQL Workbench session.
USE zippto_night_owl;

-- Step 1: Freeze cohort membership using only 28 Sep–11 Oct 2026 (IST).
DROP TEMPORARY TABLE IF EXISTS bonus_early_customer_cohorts;

CREATE TEMPORARY TABLE bonus_early_customer_cohorts AS
SELECT
    customer_id,
    CASE
        WHEN SUM(day_part = 'Night') > 0 THEN 'night_user'
        ELSE 'day_only'
    END AS cohort,
    SUM(day_part = 'Night') AS early_night_orders,
    SUM(day_part = 'Day') AS early_day_orders
FROM orders_since_launch
WHERE timestamp_ist >= '2026-09-28 00:00:00'
  AND timestamp_ist < '2026-10-12 00:00:00'
GROUP BY customer_id;

-- Step 2a: Verify the number of customers and order totals by cohort.
SELECT
    cohort,
    COUNT(*) AS customers,
    SUM(early_night_orders) AS early_night_orders,
    SUM(early_day_orders) AS early_day_orders
FROM bonus_early_customer_cohorts
GROUP BY cohort
ORDER BY cohort;

-- Step 2b: Reconcile cohort coverage to the source and check the labels.
SELECT
    COUNT(*) AS cohort_rows,
    COUNT(DISTINCT c.customer_id) AS unique_cohort_customers,
    (SELECT COUNT(DISTINCT o.customer_id)
     FROM orders_since_launch AS o
     WHERE o.timestamp_ist >= '2026-09-28 00:00:00'
       AND o.timestamp_ist < '2026-10-12 00:00:00') AS source_active_customers,
    SUM(
        (c.cohort = 'day_only' AND (c.early_night_orders <> 0 OR c.early_day_orders = 0))
        OR (c.cohort = 'night_user' AND c.early_night_orders = 0)
    ) AS invalid_labels
FROM bonus_early_customer_cohorts AS c;

-- Step 3: Compare later daytime ordering in 12 Oct–22 Nov 2026 (IST).
WITH later_day_orders AS (
    SELECT customer_id, COUNT(*) AS daytime_orders
    FROM orders_since_launch
    WHERE day_part = 'Day'
      AND timestamp_ist >= '2026-10-12 00:00:00'
      AND timestamp_ist < '2026-11-23 00:00:00'
    GROUP BY customer_id
), cohort_totals AS (
    SELECT
        c.cohort,
        COUNT(*) AS customers,
        COUNT(l.customer_id) AS customers_with_daytime_orders,
        SUM(COALESCE(l.daytime_orders, 0)) AS daytime_orders
    FROM bonus_early_customer_cohorts AS c
    LEFT JOIN later_day_orders AS l ON l.customer_id = c.customer_id
    GROUP BY c.cohort
)
SELECT
    cohort,
    customers,
    customers_with_daytime_orders,
    customers - customers_with_daytime_orders AS customers_with_zero_daytime_orders,
    daytime_orders,
    ROUND(CAST(daytime_orders AS DECIMAL(18, 8)) / customers, 4)
        AS daytime_orders_per_customer,
    ROUND(100.0 * customers_with_daytime_orders / customers, 2)
        AS customers_with_daytime_orders_pct
FROM cohort_totals
ORDER BY cohort;
