-- Run after 08_experiment_Q12.sql with the assignment data loaded.
-- Analysis unit: the assigned customer. The offer was assigned on launch day.
USE zippto_night_owl;

-- Randomization check 1: sample-ratio mismatch against the planned 50/50 split.
WITH arm_counts AS (
    SELECT experiment_group, COUNT(*) AS assigned_users
    FROM zippto_night_owl.experiment_assignment
    GROUP BY experiment_group
), expected_counts AS (
    SELECT arm_counts.*, SUM(assigned_users) OVER () / 2.0 AS expected_users
    FROM arm_counts
)
SELECT
    experiment_group,
    assigned_users,
    expected_users,
    ROUND(SUM(POW(assigned_users - expected_users, 2) / expected_users) OVER (), 6)
        AS chi_square_1df
FROM expected_counts
ORDER BY experiment_group;

-- Randomization check 2: compare pre-launch behavior per assigned customer.
WITH baseline_orders AS (
    SELECT
        customer_id,
        COUNT(*) AS pre_orders,
        SUM(CAST(gmv AS DECIMAL(12, 2))) AS pre_gmv_inr
    FROM zippto_night_owl.orders_delivered_clean
    WHERE timestamp_ist < '2026-09-28 00:00:00'
    GROUP BY customer_id
), arm_baseline AS (
    SELECT
        a.experiment_group,
        AVG(CAST(COALESCE(b.pre_orders, 0) AS DECIMAL(16, 8))) AS mean_pre_orders,
        VAR_SAMP(COALESCE(b.pre_orders, 0)) AS var_pre_orders,
        AVG(COALESCE(b.pre_gmv_inr, 0)) AS mean_pre_gmv_inr,
        VAR_SAMP(COALESCE(b.pre_gmv_inr, 0)) AS var_pre_gmv_inr
    FROM zippto_night_owl.experiment_assignment AS a
    LEFT JOIN baseline_orders AS b ON b.customer_id = a.customer_id
    GROUP BY a.experiment_group
)
SELECT
    ROUND(c.mean_pre_orders, 4) AS control_pre_orders_per_user,
    ROUND(t.mean_pre_orders, 4) AS free_pre_orders_per_user,
    ROUND((t.mean_pre_orders - c.mean_pre_orders)
        / NULLIF(SQRT((t.var_pre_orders + c.var_pre_orders) / 2), 0), 4) AS orders_smd,
    ROUND(c.mean_pre_gmv_inr, 2) AS control_pre_gmv_per_user_inr,
    ROUND(t.mean_pre_gmv_inr, 2) AS free_pre_gmv_per_user_inr,
    ROUND((t.mean_pre_gmv_inr - c.mean_pre_gmv_inr)
        / NULLIF(SQRT((t.var_pre_gmv_inr + c.var_pre_gmv_inr) / 2), 0), 4) AS gmv_smd
FROM arm_baseline AS t
CROSS JOIN arm_baseline AS c
WHERE t.experiment_group = 'free_delivery' AND c.experiment_group = 'control';

-- Session-only staging keeps subsequent checks from rescanning the full orders view.
DROP TEMPORARY TABLE IF EXISTS q12_readout_users;
DROP TEMPORARY TABLE IF EXISTS q12_readout_user_weeks;

CREATE TEMPORARY TABLE q12_readout_user_weeks AS
SELECT
    customer_id,
    DATEDIFF(DATE(timestamp_ist), '2026-09-28') DIV 7 AS week_index,
    COUNT(*) AS night_orders,
    SUM(CAST(gmv AS DECIMAL(12, 2))) AS night_gmv_inr,
    -- All night hours have a 58 INR rider cost and 7 INR packaging cost.
    SUM(0.22 * (CAST(gmv AS DECIMAL(12, 2)) - CAST(discount AS DECIMAL(12, 2)))
        + CAST(delivery_fee AS DECIMAL(12, 2)) - 58.00 - 7.00) AS night_contribution_inr
FROM zippto_night_owl.orders_since_launch
WHERE day_part = 'Night'
GROUP BY customer_id, week_index;

ALTER TABLE q12_readout_user_weeks ADD PRIMARY KEY (customer_id, week_index);

CREATE TEMPORARY TABLE q12_readout_users AS
SELECT
    a.customer_id,
    a.experiment_group,
    COALESCE(SUM(w.night_orders), 0) AS night_orders,
    COALESCE(SUM(w.night_gmv_inr), 0) AS night_gmv_inr,
    COALESCE(SUM(w.night_contribution_inr), 0) AS night_contribution_inr,
    -- Within-user change from the mean of weeks 1-2 to the mean of weeks 7-8.
    SUM(CASE
        WHEN w.week_index IN (6, 7) THEN w.night_orders
        WHEN w.week_index IN (0, 1) THEN -w.night_orders
        ELSE 0
    END) / 2.0 AS late_minus_early_orders
FROM zippto_night_owl.experiment_assignment AS a
LEFT JOIN q12_readout_user_weeks AS w ON w.customer_id = a.customer_id
GROUP BY a.customer_id, a.experiment_group;

-- Arm differences with normal-approximation 95% confidence intervals.
-- Margin is variable contribution per assigned user. The shared nightly
-- store charge is excluded from the arm comparison. Q6 covers the full charge.
-- AOV = arm GMV / arm orders. Its variance is estimated by the delta method
-- clustered by assigned customer, using (user GMV - arm AOV * user orders).
WITH user_metrics AS (
    SELECT
        q12_readout_users.*,
        SUM(night_gmv_inr) OVER (PARTITION BY experiment_group)
            / NULLIF(SUM(night_orders) OVER (PARTITION BY experiment_group), 0) AS arm_aov_inr,
        AVG(CAST(night_orders AS DECIMAL(16, 8)))
            OVER (PARTITION BY experiment_group) AS arm_avg_orders
    FROM q12_readout_users
), arm_stats AS (
    SELECT
        experiment_group,
        COUNT(*) AS users,
        AVG(CASE WHEN night_orders > 0 THEN 100.000000 ELSE 0.000000 END) AS conversion_pct,
        VAR_SAMP(CASE WHEN night_orders > 0 THEN 100.00 ELSE 0.00 END) AS conversion_var,
        AVG(CAST(night_orders AS DECIMAL(16, 8))) AS orders_per_user,
        VAR_SAMP(night_orders) AS orders_var,
        MAX(arm_aov_inr) AS aov_inr,
        VAR_SAMP((night_gmv_inr - arm_aov_inr * night_orders)
            / NULLIF(arm_avg_orders, 0)) AS aov_var,
        AVG(night_contribution_inr) AS contribution_per_user_inr,
        VAR_SAMP(night_contribution_inr) AS contribution_var,
        AVG(late_minus_early_orders) AS late_minus_early_orders,
        VAR_SAMP(late_minus_early_orders) AS novelty_var
    FROM user_metrics
    GROUP BY experiment_group
), metric_names AS (
    SELECT 1 AS metric_id, 'Conversion (%)' AS metric
    UNION ALL SELECT 2, 'Night orders per assigned user'
    UNION ALL SELECT 3, 'AOV (INR)'
    UNION ALL SELECT 4, 'Variable contribution per assigned user (INR)'
    UNION ALL SELECT 5, 'Late minus early weekly orders per assigned user'
), estimates AS (
    SELECT
        a.experiment_group,
        a.users,
        m.metric_id,
        m.metric,
        CASE m.metric_id
            WHEN 1 THEN a.conversion_pct
            WHEN 2 THEN a.orders_per_user
            WHEN 3 THEN a.aov_inr
            WHEN 4 THEN a.contribution_per_user_inr
            WHEN 5 THEN a.late_minus_early_orders
        END AS estimate,
        CASE m.metric_id
            WHEN 1 THEN a.conversion_var
            WHEN 2 THEN a.orders_var
            WHEN 3 THEN a.aov_var
            WHEN 4 THEN a.contribution_var
            WHEN 5 THEN a.novelty_var
        END AS user_variance
    FROM arm_stats AS a CROSS JOIN metric_names AS m
), estimates_with_control AS (
    SELECT
        estimates.*,
        MAX(CASE WHEN experiment_group = 'control' THEN estimate END)
            OVER (PARTITION BY metric_id) AS control_estimate,
        MAX(CASE WHEN experiment_group = 'control' THEN user_variance / users END)
            OVER (PARTITION BY metric_id) AS control_mean_variance
    FROM estimates
), contrasts AS (
    SELECT
        metric_id,
        metric,
        control_estimate,
        estimate AS free_estimate,
        estimate - control_estimate AS effect,
        SQRT(user_variance / users + control_mean_variance) AS se
    FROM estimates_with_control
    WHERE experiment_group = 'free_delivery'
)
SELECT
    metric,
    ROUND(control_estimate, 6) AS control_estimate,
    ROUND(free_estimate, 6) AS free_delivery_estimate,
    ROUND(effect, 6) AS free_minus_control,
    ROUND(effect - 1.96 * se, 6) AS ci_95_low,
    ROUND(effect + 1.96 * se, 6) AS ci_95_high,
    ROUND(effect / NULLIF(se, 0), 4) AS z_score
FROM contrasts
ORDER BY metric_id;

-- Weekly frequency effects retain every assigned customer in every week.
WITH RECURSIVE launch_weeks AS (
    SELECT 0 AS week_index
    UNION ALL
    SELECT week_index + 1 FROM launch_weeks WHERE week_index < 7
), weekly_arms AS (
    SELECT
        d.week_index,
        a.experiment_group,
        COUNT(*) AS assigned_users,
        AVG(CAST(COALESCE(w.night_orders, 0) AS DECIMAL(16, 8))) AS orders_per_user,
        VAR_SAMP(COALESCE(w.night_orders, 0)) AS user_variance
    FROM zippto_night_owl.experiment_assignment AS a
    CROSS JOIN launch_weeks AS d
    LEFT JOIN q12_readout_user_weeks AS w
        ON w.customer_id = a.customer_id AND w.week_index = d.week_index
    GROUP BY d.week_index, a.experiment_group
), weekly_arms_with_control AS (
    SELECT
        weekly_arms.*,
        MAX(CASE WHEN experiment_group = 'control' THEN orders_per_user END)
            OVER (PARTITION BY week_index) AS control_orders_per_user,
        MAX(CASE WHEN experiment_group = 'control' THEN user_variance / assigned_users END)
            OVER (PARTITION BY week_index) AS control_mean_variance
    FROM weekly_arms
), weekly_contrasts AS (
    SELECT
        week_index,
        control_orders_per_user,
        orders_per_user AS free_orders_per_user,
        orders_per_user - control_orders_per_user AS effect,
        SQRT(user_variance / assigned_users + control_mean_variance) AS se
    FROM weekly_arms_with_control
    WHERE experiment_group = 'free_delivery'
)
SELECT
    week_index + 1 AS launch_week,
    DATE_ADD('2026-09-28', INTERVAL week_index WEEK) AS week_start_ist,
    ROUND(control_orders_per_user, 6) AS control_orders_per_user,
    ROUND(free_orders_per_user, 6) AS free_orders_per_user,
    ROUND(effect, 6) AS free_minus_control,
    ROUND(effect - 1.96 * se, 6) AS ci_95_low,
    ROUND(effect + 1.96 * se, 6) AS ci_95_high,
    ROUND(100.0 * effect / NULLIF(control_orders_per_user, 0), 2) AS relative_lift_pct
FROM weekly_contrasts
ORDER BY launch_week;
