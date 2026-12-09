-- =====================================================================================
-- 04_cohort_retention.sql
-- Do customers come back? Group customers by the month of their first order (their
-- "cohort") and track what share of each cohort orders again 1, 2, 3 ... months later.
-- Concepts: date arithmetic in SQLite, self-joins through CTEs, EXISTS subqueries,
-- conditional aggregation.
--
-- Two definitions are used on purpose:
--   * Monthly retention: % of the cohort that placed an order in month N. Good for
--     a heat map, but it bounces around month to month.
--   * Cumulative repeat rate: % who placed ANY second order within 90/180/365 days.
--     Steadier and easier to compare across groups. Only customers who have had the
--     full window are included (a customer acquired in December 2025 hasn't had 90
--     days yet, and counting them would understate the rate).
-- =====================================================================================


-- name: cohort_retention
WITH first_order AS (
    SELECT customer_id, MIN(order_month) AS cohort_month
    FROM v_orders
    GROUP BY customer_id
),
activity AS (
    -- One row per customer per month in which they ordered.
    SELECT DISTINCT
           o.customer_id,
           f.cohort_month,
           (CAST(substr(o.order_month, 1, 4) AS INTEGER) - CAST(substr(f.cohort_month, 1, 4) AS INTEGER)) * 12
         + (CAST(substr(o.order_month, 6, 2) AS INTEGER) - CAST(substr(f.cohort_month, 6, 2) AS INTEGER))
               AS months_since_first
    FROM v_orders o
    JOIN first_order f ON f.customer_id = o.customer_id
),
cohort_size AS (
    SELECT cohort_month, COUNT(*) AS cohort_customers
    FROM first_order
    GROUP BY cohort_month
)
SELECT a.cohort_month,
       s.cohort_customers,
       a.months_since_first,
       COUNT(*)                                       AS active_customers,
       ROUND(100.0 * COUNT(*) / s.cohort_customers, 1) AS retention_pct
FROM activity a
JOIN cohort_size s ON s.cohort_month = a.cohort_month
GROUP BY a.cohort_month, s.cohort_customers, a.months_since_first
ORDER BY a.cohort_month, a.months_since_first;


-- name: repeat_rate_by_channel
WITH params AS (SELECT '2025-12-31' AS as_of),
first_order AS (
    SELECT customer_id, MIN(order_date) AS first_date
    FROM v_orders
    GROUP BY customer_id
),
mature AS (
    -- Customers with at least 365 days of history.
    SELECT f.customer_id, f.first_date, c.acquisition_channel
    FROM first_order f
    JOIN v_customers c ON c.customer_id = f.customer_id
    WHERE f.first_date <= date((SELECT as_of FROM params), '-365 days')
),
repeat_flags AS (
    SELECT m.customer_id,
           m.acquisition_channel,
           MAX(CASE WHEN julianday(o.order_date) - julianday(m.first_date) <= 90  THEN 1 ELSE 0 END) AS repeat_90d,
           MAX(CASE WHEN julianday(o.order_date) - julianday(m.first_date) <= 180 THEN 1 ELSE 0 END) AS repeat_180d,
           MAX(CASE WHEN julianday(o.order_date) - julianday(m.first_date) <= 365 THEN 1 ELSE 0 END) AS repeat_365d
    FROM mature m
    LEFT JOIN v_orders o
           ON o.customer_id = m.customer_id
          AND o.order_date  > m.first_date        -- strictly after the first order
    GROUP BY m.customer_id, m.acquisition_channel
)
SELECT acquisition_channel,
       COUNT(*)                          AS customers,
       ROUND(100.0 * AVG(repeat_90d), 1)  AS repeat_90d_pct,
       ROUND(100.0 * AVG(repeat_180d), 1) AS repeat_180d_pct,
       ROUND(100.0 * AVG(repeat_365d), 1) AS repeat_365d_pct
FROM repeat_flags
GROUP BY acquisition_channel
ORDER BY repeat_365d_pct DESC;


-- name: holiday_vs_regular_cohorts
-- Holiday (Nov-Dec) shoppers look like a growth win. Do they stick around?
-- The breakdown by discount and channel shows *why* the rates differ.
WITH params AS (SELECT '2025-12-31' AS as_of),
first_order AS (
    SELECT customer_id, order_date AS first_date, discount_pct AS first_discount
    FROM (
        SELECT o.*,
               ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date, order_id) AS rn
        FROM v_orders o
    )
    WHERE rn = 1
),
flags AS (
    SELECT f.customer_id,
           c.acquisition_channel,
           CASE WHEN CAST(strftime('%m', f.first_date) AS INTEGER) IN (11, 12)
                THEN 'Holiday (Nov-Dec)' ELSE 'Rest of year' END        AS cohort_type,
           CASE WHEN f.first_discount > 0 THEN 1 ELSE 0 END              AS used_discount,
           EXISTS (
               SELECT 1 FROM v_orders o
               WHERE o.customer_id = f.customer_id
                 AND o.order_date  > f.first_date
                 AND julianday(o.order_date) - julianday(f.first_date) <= 90
           )                                                             AS repeat_90d
    FROM first_order f
    JOIN v_customers c ON c.customer_id = f.customer_id
    WHERE f.first_date <= date((SELECT as_of FROM params), '-90 days')
)
SELECT cohort_type,
       COUNT(*)                                                     AS customers,
       ROUND(100.0 * AVG(used_discount), 1)                         AS pct_first_order_discounted,
       ROUND(100.0 * AVG(acquisition_channel = 'Paid Social'), 1)   AS pct_from_paid_social,
       ROUND(100.0 * AVG(repeat_90d), 1)                            AS repeat_90d_pct
FROM flags
GROUP BY cohort_type;


-- name: repeat_rate_by_first_discount
-- Same flags, split by whether the first order used a discount code.
WITH params AS (SELECT '2025-12-31' AS as_of),
first_order AS (
    SELECT customer_id, order_date AS first_date, discount_pct AS first_discount
    FROM (
        SELECT o.*,
               ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date, order_id) AS rn
        FROM v_orders o
    )
    WHERE rn = 1
),
flags AS (
    SELECT f.customer_id,
           CASE WHEN f.first_discount > 0 THEN 'Discounted first order'
                ELSE 'Full-price first order' END AS first_order_type,
           EXISTS (
               SELECT 1 FROM v_orders o
               WHERE o.customer_id = f.customer_id
                 AND o.order_date  > f.first_date
                 AND julianday(o.order_date) - julianday(f.first_date) <= 180
           ) AS repeat_180d
    FROM first_order f
    WHERE f.first_date <= date((SELECT as_of FROM params), '-180 days')
)
SELECT first_order_type,
       COUNT(*)                            AS customers,
       ROUND(100.0 * AVG(repeat_180d), 1)  AS repeat_180d_pct
FROM flags
GROUP BY first_order_type
ORDER BY repeat_180d_pct DESC;
