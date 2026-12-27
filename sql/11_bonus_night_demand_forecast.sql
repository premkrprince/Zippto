-- Bonus 2. Forecast delivered night orders across all four cities in IST.
-- Run all statements in the same MySQL Workbench session.
USE zippto_night_owl;

-- Step 1: Keep one row per observed night, including possible zero-order nights.
DROP TEMPORARY TABLE IF EXISTS bonus_nightly_demand;

CREATE TEMPORARY TABLE bonus_nightly_demand AS
WITH RECURSIVE observed_dates AS (
    SELECT CAST('2026-09-28' AS DATE) AS night_date
    UNION ALL
    SELECT night_date + INTERVAL 1 DAY
    FROM observed_dates
    WHERE night_date < '2026-11-22'
), delivered_by_night AS (
    SELECT DATE(timestamp_ist) AS night_date, COUNT(*) AS night_orders
    FROM orders_since_launch
    WHERE day_part = 'Night'
      AND timestamp_ist >= '2026-09-28 00:00:00'
      AND timestamp_ist < '2026-11-23 00:00:00'
    GROUP BY DATE(timestamp_ist)
)
SELECT
    d.night_date,
    COALESCE(n.night_orders, 0) AS night_orders
FROM observed_dates AS d
LEFT JOIN delivered_by_night AS n ON n.night_date = d.night_date;

SELECT
    MIN(night_date) AS first_night,
    MAX(night_date) AS last_night,
    COUNT(*) AS nights,
    SUM(night_orders = 0) AS zero_order_nights,
    SUM(night_orders) AS observed_night_orders
FROM bonus_nightly_demand;

-- Step 2: Fit on 12 Oct–8 Nov, predict 9–22 Nov without using holdout observations.
-- Both models use the same 28 training nights and a fixed forecast origin.
WITH fitted_baselines AS (
    SELECT
        night_date,
        night_orders,
        AVG(CASE WHEN night_date >= '2026-10-12' AND night_date < '2026-11-09'
            THEN CAST(night_orders AS DECIMAL(16, 8)) END) OVER () AS flat_forecast,
        AVG(CASE WHEN night_date >= '2026-10-12' AND night_date < '2026-11-09'
            THEN CAST(night_orders AS DECIMAL(16, 8)) END)
            OVER (PARTITION BY WEEKDAY(night_date)) AS weekday_forecast
    FROM bonus_nightly_demand
), models AS (
    SELECT 'flat_28_night_mean' AS model
    UNION ALL
    SELECT 'four_weekday_mean'
), holdout_errors AS (
    SELECT
        m.model,
        f.night_orders AS actual,
        CASE WHEN m.model = 'flat_28_night_mean' THEN f.flat_forecast
             ELSE f.weekday_forecast END - f.night_orders AS error
    FROM fitted_baselines AS f
    CROSS JOIN models AS m
    WHERE f.night_date >= '2026-11-09'
)
SELECT
    model,
    COUNT(*) AS holdout_nights,
    SUM(actual) AS holdout_actual_orders,
    ROUND(AVG(ABS(error)), 2) AS mae_orders_per_night,
    ROUND(100.0 * SUM(ABS(error)) / NULLIF(SUM(actual), 0), 2) AS wape_pct,
    ROUND(AVG(error), 2) AS bias_orders_per_night
FROM holdout_errors
GROUP BY model
ORDER BY mae_orders_per_night, model;

-- Step 3: Refit the lower-error model on 26 Oct–22 Nov and project four weeks.
-- The flat baseline uses no trend or calendar adjustment.
WITH RECURSIVE future_dates AS (
    SELECT CAST('2026-11-23' AS DATE) AS night_date
    UNION ALL
    SELECT night_date + INTERVAL 1 DAY
    FROM future_dates
    WHERE night_date < '2026-12-20'
), final_fit AS (
    SELECT
        COUNT(*) AS training_nights,
        SUM(night_orders) AS training_orders,
        AVG(CAST(night_orders AS DECIMAL(16, 8))) AS orders_per_night
    FROM bonus_nightly_demand
    WHERE night_date >= '2026-10-26'
)
SELECT
    DATEDIFF(d.night_date, '2026-11-23') DIV 7 + 1 AS forecast_week,
    MIN(d.night_date) AS week_start_ist,
    MAX(d.night_date) AS week_end_ist,
    MAX(f.training_nights) AS refit_nights,
    MAX(f.training_orders) AS refit_orders,
    ROUND(MAX(f.orders_per_night), 2) AS forecast_orders_per_night,
    ROUND(SUM(f.orders_per_night), 0) AS forecast_weekly_orders
FROM future_dates AS d
CROSS JOIN final_fit AS f
GROUP BY forecast_week
ORDER BY forecast_week;
