-- Load the original Zippto Night Owl v1.1 orders CSV into a raw table.
CREATE DATABASE IF NOT EXISTS zippto_night_owl
    CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS zippto_night_owl.orders_raw (
    order_id          VARCHAR(32),
    customer_id       VARCHAR(32),
    store_id          VARCHAR(32),
    rider_id          VARCHAR(32),
    city              VARCHAR(64),
    created_at        VARCHAR(32),
    source_system     VARCHAR(32),
    status            VARCHAR(32),
    gmv               VARCHAR(32),
    discount          VARCHAR(32),
    delivery_fee      VARCHAR(32),
    promo_code        VARCHAR(64),
    promised_minutes  VARCHAR(16),
    delivered_minutes VARCHAR(16),
    is_test           VARCHAR(8)
) ENGINE = InnoDB;

-- For a fresh import, check that raw_rows is zero and that both the MySQL
-- server and the client permit LOAD DATA LOCAL. Replace the example path.
SELECT COUNT(*) AS raw_rows
FROM zippto_night_owl.orders_raw;

SHOW GLOBAL VARIABLES LIKE 'local_infile';

-- Run the following block only when loading an empty raw table.
-- LOAD DATA LOCAL INFILE 'C:/path/to/orders.csv'
-- INTO TABLE zippto_night_owl.orders_raw
-- CHARACTER SET utf8mb4
-- FIELDS TERMINATED BY ',' ESCAPED BY ''
-- LINES TERMINATED BY '\n'
-- IGNORE 1 LINES;
-- SHOW WARNINGS;

-- Expected: 340249 raw rows, 280899 empty promo codes, 18921 empty durations.
SELECT
    COUNT(*) AS raw_rows,
    SUM(promo_code = '') AS empty_promo_fields,
    SUM(delivered_minutes = '') AS empty_delivery_minutes
FROM zippto_night_owl.orders_raw;
