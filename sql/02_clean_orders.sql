-- Inspect raw city variants. Brackets reveal any trailing spaces.
SELECT
    CONCAT('[', city, ']') COLLATE utf8mb4_bin AS city_variant,
    COUNT(*) AS raw_rows
FROM zippto_night_owl.orders_raw
GROUP BY city_variant
ORDER BY city_variant;

CREATE OR REPLACE VIEW zippto_night_owl.orders_normalized AS
SELECT
    r.*,
    CASE
        WHEN LOWER(TRIM(r.city)) IN ('bengaluru', 'bangalore', 'blr') THEN 'Bengaluru'
        WHEN LOWER(TRIM(r.city)) IN ('gurugram', 'gurgaon') THEN 'Gurugram'
        WHEN LOWER(TRIM(r.city)) IN ('hyderabad', 'hyd') THEN 'Hyderabad'
        WHEN LOWER(TRIM(r.city)) IN ('mumbai', 'bombay') THEN 'Mumbai'
    END AS city_clean,
    CASE
        WHEN r.source_system = 'legacy_pos' AND RIGHT(r.created_at, 1) = 'Z'
            THEN DATE_ADD(
                STR_TO_DATE(r.created_at, '%Y-%m-%dT%H:%i:%sZ'),
                INTERVAL 330 MINUTE
            )
        WHEN r.source_system = 'app' AND RIGHT(r.created_at, 1) <> 'Z'
            THEN STR_TO_DATE(r.created_at, '%Y-%m-%d %H:%i:%s')
    END AS timestamp_ist
FROM zippto_night_owl.orders_raw AS r;

-- Expected: 340249 rows, with zero unmapped cities and unparsed timestamps.
SELECT
    COUNT(*) AS rows_after_normalizing,
    SUM(city_clean IS NULL) AS unmapped_cities,
    SUM(timestamp_ist IS NULL) AS unparsed_timestamps
FROM zippto_night_owl.orders_normalized;

-- Q11 counts UTC-marked rows before any deduplication or status filters.
-- Expected: 102224.
SELECT COUNT(*) AS raw_utc_rows
FROM zippto_night_owl.orders_raw
WHERE RIGHT(created_at, 1) = 'Z';

-- Keep status in the comparison so different event types can remain distinct.
CREATE OR REPLACE VIEW zippto_night_owl.orders_deduped AS
SELECT DISTINCT
    order_id,
    customer_id,
    store_id,
    rider_id,
    city_clean,
    timestamp_ist,
    status,
    gmv,
    discount,
    delivery_fee,
    promo_code,
    promised_minutes,
    delivered_minutes,
    is_test
FROM zippto_night_owl.orders_normalized;

-- Q10 expected: 340249 before, 336547 after, 3702 duplicate rows removed.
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

-- Remaining same-ID, same-status rows would need review. Expected: zero groups.
SELECT order_id, status, COUNT(*) AS remaining_rows
FROM zippto_night_owl.orders_deduped
GROUP BY order_id, status
HAVING COUNT(*) > 1;

-- Count test rows before and after dedupe. Expected: 917 raw, 900 deduped.
SELECT
    (SELECT COUNT(*) FROM zippto_night_owl.orders_raw WHERE is_test = 'True') AS raw_test_rows,
    (SELECT COUNT(*) FROM zippto_night_owl.orders_deduped WHERE is_test = 'True') AS deduped_test_rows;

SELECT status, is_test, COUNT(*) AS row_count
FROM zippto_night_owl.orders_deduped
GROUP BY status, is_test
ORDER BY status, is_test;

CREATE OR REPLACE VIEW zippto_night_owl.orders_delivered_clean AS
SELECT *
FROM zippto_night_owl.orders_deduped
WHERE status = 'DELIVERED'
  AND is_test = 'False';

-- Q1 covers all 16 weeks. Expected: 316981 clean delivered orders.
SELECT COUNT(*) AS clean_delivered_orders
FROM zippto_night_owl.orders_delivered_clean;
