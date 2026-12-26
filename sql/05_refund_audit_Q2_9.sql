-- Check whether the supplied refund IDs can be linked to non-test deliveries.
-- Grouping the raw rows by order ID prevents duplicate copies inflating the counts.
WITH refund_ids AS (
    SELECT
        order_id,
        MAX(status = 'DELIVERED') AS has_delivery
    FROM zippto_night_owl.orders_raw
    WHERE is_test = 'False'
      AND status IN ('DELIVERED', 'REFUNDED')
    GROUP BY order_id
    HAVING MAX(status = 'REFUNDED') = 1
)
SELECT
    COUNT(*) AS refund_order_ids,
    COALESCE(SUM(has_delivery), 0) AS matched_delivery_ids,
    COUNT(*) - COALESCE(SUM(has_delivery), 0) AS unmatched_refund_ids
FROM refund_ids;

-- Inspect post-launch refund records using their own normalized timestamps.
-- Refund GMV is stored as negative; the leading minus displays its magnitude.
SELECT
    CASE WHEN HOUR(timestamp_ist) < 4 THEN 'Night' ELSE 'Day' END AS day_part,
    COUNT(*) AS refund_rows,
    SUM(CAST(gmv AS DECIMAL(12, 2)) >= 0) AS nonnegative_gmv_rows,
    -SUM(CAST(gmv AS DECIMAL(12, 2))) AS refunded_gmv_inr
FROM zippto_night_owl.orders_deduped
WHERE status = 'REFUNDED'
  AND is_test = 'False'
  AND timestamp_ist >= '2026-09-28 00:00:00'
GROUP BY day_part
ORDER BY day_part;
