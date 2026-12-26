-- Night starts at 00:00 IST and ends before 04:00 IST.
CREATE OR REPLACE VIEW zippto_night_owl.orders_since_launch AS
SELECT
    d.*,
    CASE
        WHEN HOUR(d.timestamp_ist) < 4 THEN 'Night'
        ELSE 'Day'
    END AS day_part
FROM zippto_night_owl.orders_delivered_clean AS d
WHERE d.timestamp_ist >= '2026-09-28 00:00:00';

-- CSV cross-check: 144383 day orders and 29343 night orders.
SELECT
    day_part,
    COUNT(*) AS order_count,
    MIN(timestamp_ist) AS first_order_ist
FROM zippto_night_owl.orders_since_launch
GROUP BY day_part
ORDER BY day_part;
