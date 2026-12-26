-- Load experiment_assignment.csv once into an empty table before running Q12.
CREATE TABLE IF NOT EXISTS zippto_night_owl.experiment_assignment (
    customer_id VARCHAR(32) PRIMARY KEY,
    experiment_group VARCHAR(32) NOT NULL,
    assigned_at DATE NOT NULL
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4;

-- Import the supplied CSV with the SQL client's CSV loader, or replace the
-- path and run this block if the client and server permit LOAD DATA LOCAL.
-- LOAD DATA LOCAL INFILE 'C:/path/to/experiment_assignment.csv'
-- INTO TABLE zippto_night_owl.experiment_assignment
-- CHARACTER SET utf8mb4
-- FIELDS TERMINATED BY ',' ESCAPED BY ''
-- LINES TERMINATED BY '\n'
-- IGNORE 1 LINES;

-- Check the size and assignment dates of each group before joining orders.
SELECT
    experiment_group,
    COUNT(*) AS assigned_users,
    MIN(assigned_at) AS first_assignment_date,
    MAX(assigned_at) AS last_assignment_date
FROM zippto_night_owl.experiment_assignment
GROUP BY experiment_group
ORDER BY experiment_group;

-- One row per assigned customer, including customers with zero night orders.
CREATE OR REPLACE VIEW zippto_night_owl.experiment_night_orders_by_user AS
WITH night_orders AS (
    SELECT customer_id, COUNT(*) AS night_order_count
    FROM zippto_night_owl.orders_since_launch
    WHERE day_part = 'Night'
    GROUP BY customer_id
)
SELECT
    a.customer_id,
    a.experiment_group,
    COALESCE(n.night_order_count, 0) AS night_orders
FROM zippto_night_owl.experiment_assignment AS a
LEFT JOIN night_orders AS n ON n.customer_id = a.customer_id;

-- Q12. Compare orders per assigned user and compute relative lift vs control.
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
