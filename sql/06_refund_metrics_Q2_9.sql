-- The Q2/Q9 audit found zero refund IDs matching a non-test delivered order.
-- Aggregate refunds by their own recorded city and IST timestamp.

-- Q2. Rank cities by delivered GMV less recorded refund GMV since launch.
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

-- Q9. Compare refund GMV to delivered GMV in the same recorded time band.
-- The supplied IDs do not allow attribution to the original order's time band.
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
