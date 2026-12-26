-- Calculate order-level contribution before the fixed night store charge.
-- Rate and packaging come from cost_sheet.json. Rider bands are equivalent
-- to the 24 IST-hour entries in cost_rider_by_hour.csv.
CREATE OR REPLACE VIEW zippto_night_owl.order_margin_components AS
WITH typed_orders AS (
    SELECT
        store_id,
        city_clean,
        day_part,
        HOUR(timestamp_ist) AS order_hour_ist,
        CAST(gmv AS DECIMAL(12, 2)) AS gross_gmv_inr,
        CAST(discount AS DECIMAL(12, 2)) AS discount_inr,
        CAST(delivery_fee AS DECIMAL(12, 2)) AS delivery_fee_inr
    FROM zippto_night_owl.orders_since_launch
)
SELECT
    store_id,
    city_clean,
    day_part,
    0.22 * (gross_gmv_inr - discount_inr) + delivery_fee_inr AS net_revenue_inr,
    CASE
        WHEN order_hour_ist BETWEEN 0 AND 3 THEN 58.00
        WHEN order_hour_ist IN (4, 5, 22, 23) THEN 42.00
        ELSE 34.00
    END AS rider_cost_inr,
    7.00 AS packaging_cost_inr
FROM typed_orders;

-- The 16 night-enabled store IDs are the True rows from stores.csv.
-- The observed post-launch data window is 28 Sep through 22 Nov, inclusive.
CREATE OR REPLACE VIEW zippto_night_owl.store_night_calendar AS
WITH RECURSIVE night_dates AS (
    SELECT CAST('2026-09-28' AS DATE) AS night_date
    UNION ALL
    SELECT night_date + INTERVAL 1 DAY
    FROM night_dates
    WHERE night_date < '2026-11-22'
), enabled_stores AS (
    SELECT 'SBEN00' AS store_id, 'Bengaluru' AS city_clean
    UNION ALL SELECT 'SBEN01', 'Bengaluru'
    UNION ALL SELECT 'SBEN02', 'Bengaluru'
    UNION ALL SELECT 'SBEN03', 'Bengaluru'
    UNION ALL SELECT 'SGUR00', 'Gurugram'
    UNION ALL SELECT 'SGUR01', 'Gurugram'
    UNION ALL SELECT 'SGUR02', 'Gurugram'
    UNION ALL SELECT 'SGUR03', 'Gurugram'
    UNION ALL SELECT 'SHYD00', 'Hyderabad'
    UNION ALL SELECT 'SHYD01', 'Hyderabad'
    UNION ALL SELECT 'SHYD02', 'Hyderabad'
    UNION ALL SELECT 'SHYD03', 'Hyderabad'
    UNION ALL SELECT 'SMUM00', 'Mumbai'
    UNION ALL SELECT 'SMUM01', 'Mumbai'
    UNION ALL SELECT 'SMUM02', 'Mumbai'
    UNION ALL SELECT 'SMUM03', 'Mumbai'
)
SELECT s.store_id, s.city_clean, d.night_date, 2300.00 AS fixed_store_cost_inr
FROM enabled_stores AS s
CROSS JOIN night_dates AS d;

-- Audit the full calendar. LEFT JOIN preserves nights with no delivered orders.
WITH night_orders_by_store_date AS (
    SELECT store_id, DATE(timestamp_ist) AS night_date, COUNT(*) AS delivered_orders
    FROM zippto_night_owl.orders_since_launch
    WHERE day_part = 'Night'
    GROUP BY store_id, DATE(timestamp_ist)
)
SELECT
    COUNT(DISTINCT c.store_id) AS enabled_stores,
    COUNT(DISTINCT c.night_date) AS nights,
    COUNT(*) AS eligible_store_nights,
    SUM(COALESCE(n.delivered_orders, 0) = 0) AS zero_order_store_nights,
    SUM(COALESCE(n.delivered_orders, 0)) AS night_orders_on_calendar,
    SUM(c.fixed_store_cost_inr) AS fixed_store_cost_inr
FROM zippto_night_owl.store_night_calendar AS c
LEFT JOIN night_orders_by_store_date AS n
    ON n.store_id = c.store_id AND n.night_date = c.night_date;

-- Order activity and fixed charges are separate inputs to the same city total.
-- Fixed costs remain in the result even if a city has zero night orders.
CREATE OR REPLACE VIEW zippto_night_owl.margin_by_city_day_part AS
WITH margin_inputs AS (
    SELECT
        city_clean,
        day_part,
        COUNT(*) AS delivered_orders,
        SUM(net_revenue_inr - rider_cost_inr - packaging_cost_inr) AS before_store_cost_inr,
        0.00 AS fixed_store_cost_inr
    FROM zippto_night_owl.order_margin_components
    GROUP BY city_clean, day_part

    UNION ALL

    SELECT
        city_clean,
        'Night' AS day_part,
        0 AS delivered_orders,
        0.00 AS before_store_cost_inr,
        SUM(fixed_store_cost_inr) AS fixed_store_cost_inr
    FROM zippto_night_owl.store_night_calendar
    GROUP BY city_clean
)
SELECT
    city_clean,
    day_part,
    SUM(delivered_orders) AS delivered_orders,
    SUM(before_store_cost_inr) AS before_store_cost_inr,
    SUM(fixed_store_cost_inr) AS fixed_store_cost_inr,
    SUM(before_store_cost_inr - fixed_store_cost_inr) AS total_contribution_inr
FROM margin_inputs
GROUP BY city_clean, day_part;

-- Q6. Sum city totals first so the overall margin is weighted by order volume.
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

-- Q7. The first row is the weakest city by contribution per night order.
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
