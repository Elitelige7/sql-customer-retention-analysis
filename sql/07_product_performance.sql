-- =====================================================================================
-- 07_product_performance.sql
-- Which categories make money once returns are counted? Which products carry the
-- business? And does what a customer buys FIRST predict whether they come back?
-- Concepts: running totals with window frames, RANK(), line-level vs order-level
-- grain, picking the "top" row per group with ROW_NUMBER().
-- =====================================================================================


-- name: category_performance
WITH lines AS (
    SELECT p.category,
           o.order_id,
           o.status,
           l.quantity,
           CASE WHEN o.status = 'completed'
                THEN l.quantity * l.unit_price * (1 - o.discount_pct) ELSE 0 END AS line_revenue,
           CASE WHEN o.status = 'completed'
                THEN l.quantity * p.unit_cost ELSE 0 END                         AS line_cogs
    FROM v_order_lines l
    JOIN v_orders o ON o.order_id = l.order_id
    JOIN products p ON p.product_id = l.product_id
)
SELECT category,
       SUM(quantity)                                                     AS units,
       ROUND(SUM(line_revenue), 0)                                       AS net_revenue,
       ROUND(100.0 * SUM(line_revenue) / SUM(SUM(line_revenue)) OVER (), 1) AS pct_of_revenue,
       ROUND(SUM(line_revenue - line_cogs), 0)                           AS gross_profit,
       ROUND(100.0 * SUM(line_revenue - line_cogs) / SUM(line_revenue), 1) AS gross_margin_pct,
       -- Return rate at the order level: of orders containing this category, how many
       -- came back?
       ROUND(100.0 * COUNT(DISTINCT CASE WHEN status = 'returned' THEN order_id END)
                   / COUNT(DISTINCT order_id), 1)                        AS order_return_rate_pct
FROM lines
GROUP BY category
ORDER BY net_revenue DESC;


-- name: product_pareto
WITH product_revenue AS (
    SELECT p.product_id,
           p.product_name,
           p.category,
           SUM(CASE WHEN o.status = 'completed'
                    THEN l.quantity * l.unit_price * (1 - o.discount_pct) ELSE 0 END) AS net_revenue
    FROM v_order_lines l
    JOIN v_orders o ON o.order_id = l.order_id
    JOIN products p ON p.product_id = l.product_id
    GROUP BY p.product_id, p.product_name, p.category
)
SELECT RANK() OVER (ORDER BY net_revenue DESC)                          AS revenue_rank,
       product_name,
       category,
       ROUND(net_revenue, 0)                                            AS net_revenue,
       ROUND(100.0 * SUM(net_revenue) OVER (ORDER BY net_revenue DESC
                                            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
                   / SUM(net_revenue) OVER (), 1)                       AS cumulative_share_pct
FROM product_revenue
ORDER BY revenue_rank;


-- name: first_category_repeat_rate
-- The "lead" category of a first order = the category of its highest-value line.
WITH params AS (SELECT '2025-12-31' AS as_of),
first_order AS (
    SELECT customer_id, order_id, order_date AS first_date
    FROM (
        SELECT o.*,
               ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date, order_id) AS rn
        FROM v_orders o
    )
    WHERE rn = 1
),
lead_category AS (
    SELECT order_id, category
    FROM (
        SELECT l.order_id,
               p.category,
               ROW_NUMBER() OVER (PARTITION BY l.order_id
                                  ORDER BY l.quantity * l.unit_price DESC, l.line_id) AS rn
        FROM v_order_lines l
        JOIN products p ON p.product_id = l.product_id
    )
    WHERE rn = 1
),
flags AS (
    SELECT f.customer_id,
           lc.category AS first_category,
           EXISTS (
               SELECT 1 FROM v_orders o
               WHERE o.customer_id = f.customer_id
                 AND o.order_date  > f.first_date
                 AND julianday(o.order_date) - julianday(f.first_date) <= 365
           ) AS repeat_365d
    FROM first_order f
    JOIN lead_category lc ON lc.order_id = f.order_id
    WHERE f.first_date <= date((SELECT as_of FROM params), '-365 days')
)
SELECT first_category,
       COUNT(*)                            AS customers,
       ROUND(100.0 * AVG(repeat_365d), 1)  AS repeat_365d_pct
FROM flags
GROUP BY first_category
ORDER BY repeat_365d_pct DESC;
