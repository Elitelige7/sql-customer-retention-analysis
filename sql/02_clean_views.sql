-- =====================================================================================
-- 02_clean_views.sql
-- Cleaning decisions, written once as views so every analysis query uses the same
-- definitions. (If cleaning lived inside each query, two reports could disagree on
-- "revenue" just because one forgot a filter.)
--
--   v_customers   real customers only (QA/test accounts removed)
--   v_order_lines order lines with checkout-bug duplicates collapsed
--   v_orders      one row per non-cancelled order from a real customer, with money
--                 columns calculated
-- =====================================================================================

DROP VIEW IF EXISTS v_orders;
DROP VIEW IF EXISTS v_order_lines;
DROP VIEW IF EXISTS v_customers;

CREATE VIEW v_customers AS
SELECT *
FROM customers
WHERE email NOT LIKE '%@lumenhome-test.com'
  AND acquisition_channel <> 'Internal';


-- Collapse duplicated lines: same order + product + quantity + price.
CREATE VIEW v_order_lines AS
SELECT MIN(line_id) AS line_id,
       order_id,
       product_id,
       quantity,
       unit_price
FROM order_items
GROUP BY order_id, product_id, quantity, unit_price;


-- Order-level money.
--   gross_sales   = list price x quantity
--   net_revenue   = gross_sales after the order discount; $0 if the order was returned
--   gross_profit  = net_revenue - cost of goods (cost is $0 for returns, assuming
--                   returned goods are restocked)
CREATE VIEW v_orders AS
WITH order_totals AS (
    SELECT l.order_id,
           SUM(l.quantity * l.unit_price) AS gross_sales,
           SUM(l.quantity * p.unit_cost)  AS cogs,
           SUM(l.quantity)                AS units
    FROM v_order_lines l
    JOIN products p ON p.product_id = l.product_id
    GROUP BY l.order_id
)
SELECT o.order_id,
       o.customer_id,
       o.order_date,
       strftime('%Y-%m', o.order_date)                           AS order_month,
       o.status,
       o.discount_pct,
       t.units,
       ROUND(t.gross_sales, 2)                                    AS gross_sales,
       CASE WHEN o.status = 'completed'
            THEN ROUND(t.gross_sales * (1 - o.discount_pct), 2) ELSE 0 END AS net_revenue,
       CASE WHEN o.status = 'completed'
            THEN ROUND(t.gross_sales * (1 - o.discount_pct) - t.cogs, 2) ELSE 0 END AS gross_profit
FROM orders o
JOIN order_totals t ON t.order_id = o.order_id
JOIN v_customers c  ON c.customer_id = o.customer_id
WHERE o.status <> 'cancelled';
