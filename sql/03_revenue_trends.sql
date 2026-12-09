-- =====================================================================================
-- 03_revenue_trends.sql
-- How is the business growing, and how much of that growth comes from existing
-- customers coming back versus new ones?
-- Concepts: CTEs, ROW_NUMBER(), LAG() for period-over-period change, named WINDOW.
-- =====================================================================================


-- name: monthly_revenue
WITH ranked_orders AS (
    -- order_seq = 1 marks each customer's first order, so every order can be labelled
    -- "new customer" or "returning customer".
    SELECT o.*,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date, order_id) AS order_seq
    FROM v_orders o
),
monthly AS (
    SELECT order_month,
           COUNT(*)                                                    AS orders,
           COUNT(DISTINCT customer_id)                                 AS active_customers,
           SUM(CASE WHEN order_seq = 1 THEN 1 ELSE 0 END)              AS new_customers,
           ROUND(SUM(net_revenue), 2)                                  AS net_revenue,
           ROUND(SUM(CASE WHEN order_seq = 1 THEN net_revenue END), 2) AS new_customer_revenue,
           ROUND(SUM(CASE WHEN order_seq > 1 THEN net_revenue END), 2) AS returning_customer_revenue,
           ROUND(SUM(gross_profit), 2)                                 AS gross_profit,
           -- AOV over completed orders only; returns would drag it toward $0.
           ROUND(SUM(net_revenue) / SUM(CASE WHEN status = 'completed' THEN 1 END), 2) AS avg_order_value
    FROM ranked_orders
    GROUP BY order_month
)
SELECT m.*,
       ROUND(100.0 * (net_revenue - LAG(net_revenue)     OVER w) / LAG(net_revenue)     OVER w, 1) AS mom_growth_pct,
       ROUND(100.0 * (net_revenue - LAG(net_revenue, 12) OVER w) / LAG(net_revenue, 12) OVER w, 1) AS yoy_growth_pct,
       ROUND(100.0 * returning_customer_revenue / net_revenue, 1)                                     AS returning_revenue_share_pct
FROM monthly m
WINDOW w AS (ORDER BY order_month)
ORDER BY order_month;


-- name: annual_summary
WITH ranked_orders AS (
    SELECT o.*,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date, order_id) AS order_seq
    FROM v_orders o
),
yearly AS (
    SELECT substr(order_month, 1, 4)                         AS year,
           ROUND(SUM(net_revenue), 0)                        AS net_revenue,
           ROUND(SUM(gross_profit), 0)                       AS gross_profit,
           COUNT(*)                                          AS orders,
           COUNT(DISTINCT customer_id)                       AS active_customers,
           SUM(CASE WHEN order_seq = 1 THEN 1 ELSE 0 END)    AS new_customers,
           ROUND(SUM(net_revenue) / SUM(CASE WHEN status = 'completed' THEN 1 END), 2) AS avg_order_value,
           ROUND(100.0 * SUM(CASE WHEN order_seq > 1 THEN net_revenue END) / SUM(net_revenue), 1) AS returning_revenue_share_pct
    FROM ranked_orders
    GROUP BY substr(order_month, 1, 4)
)
SELECT y.*,
       ROUND(100.0 * gross_profit / net_revenue, 1)                                              AS gross_margin_pct,
       ROUND(100.0 * (net_revenue - LAG(net_revenue) OVER (ORDER BY year)) / LAG(net_revenue) OVER (ORDER BY year), 1) AS revenue_growth_pct
FROM yearly y
ORDER BY year;
