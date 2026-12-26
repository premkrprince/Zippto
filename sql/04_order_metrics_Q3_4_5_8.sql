-- Q3. Night share among all delivered orders since launch.
SELECT
    SUM(day_part = 'Night') AS night_orders,
    COUNT(*) AS total_orders,
    ROUND(100.0 * SUM(day_part = 'Night') / NULLIF(COUNT(*), 0), 2) AS night_share_pct
FROM zippto_night_owl.orders_since_launch;

-- Q4 and Q5. Average basket GMV and the share delivered within the promise.
-- Raw money and duration fields are stored as text, so cast before using them.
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

-- Q8. Repeat customers are customers with two or more delivered night orders.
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
