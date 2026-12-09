-- =====================================================================================
-- 01_data_quality_checks.sql
-- Run BEFORE any analysis. Each query looks for one kind of problem.
-- Every block starting with "-- name:" is run by src/run_analysis.py and saved to
-- outputs/<name>.csv.
-- =====================================================================================


-- name: dq_table_row_counts
-- Sanity check: how big is each table, and does the date range make sense?
SELECT 'customers' AS table_name, COUNT(*) AS row_count,
       MIN(signup_date) AS min_date, MAX(signup_date) AS max_date
FROM customers
UNION ALL
SELECT 'orders', COUNT(*), MIN(order_date), MAX(order_date) FROM orders
UNION ALL
SELECT 'order_items', COUNT(*), NULL, NULL FROM order_items
UNION ALL
SELECT 'products', COUNT(*), NULL, NULL FROM products
UNION ALL
SELECT 'marketing_spend', COUNT(*), MIN(month), MAX(month) FROM marketing_spend;


-- name: dq_orphan_records
-- Referential integrity: order lines without an order, orders without a customer,
-- lines pointing at a product that doesn't exist. SQLite doesn't enforce foreign keys
-- by default, so this has to be checked by hand.
SELECT 'order_items without order' AS check_name, COUNT(*) AS problem_rows
FROM order_items oi
LEFT JOIN orders o ON o.order_id = oi.order_id
WHERE o.order_id IS NULL
UNION ALL
SELECT 'orders without customer', COUNT(*)
FROM orders o
LEFT JOIN customers c ON c.customer_id = o.customer_id
WHERE c.customer_id IS NULL
UNION ALL
SELECT 'order_items without product', COUNT(*)
FROM order_items oi
LEFT JOIN products p ON p.product_id = oi.product_id
WHERE p.product_id IS NULL
UNION ALL
SELECT 'orders with no lines', COUNT(*)
FROM orders o
WHERE NOT EXISTS (SELECT 1 FROM order_items oi WHERE oi.order_id = o.order_id);


-- name: dq_duplicate_order_lines
-- The same product, quantity and price appearing twice on one order. Each order line
-- has its own line_id, so these are not exact-duplicate rows; they're a checkout event
-- firing twice. Left in, they'd inflate revenue.
WITH line_counts AS (
    SELECT order_id, product_id, quantity, unit_price, COUNT(*) AS copies
    FROM order_items
    GROUP BY order_id, product_id, quantity, unit_price
    HAVING COUNT(*) > 1
)
SELECT COUNT(*)                                      AS duplicated_lines,
       COUNT(DISTINCT order_id)                      AS affected_orders,
       ROUND(SUM((copies - 1) * quantity * unit_price), 2) AS inflated_revenue_usd
FROM line_counts;


-- name: dq_test_accounts
-- Internal QA accounts: test email domain and orders at 100% discount.
-- They aren't real customers, so they're excluded from every metric.
SELECT c.acquisition_channel,
       COUNT(DISTINCT c.customer_id)               AS customers,
       COUNT(o.order_id)                           AS orders,
       SUM(CASE WHEN o.discount_pct >= 1 THEN 1 ELSE 0 END) AS orders_at_100pct_discount
FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE c.email LIKE '%@lumenhome-test.com'
   OR c.acquisition_channel = 'Internal'
GROUP BY c.acquisition_channel;


-- name: dq_order_status_mix
-- How many orders are cancelled or returned? This drives the revenue definition:
-- cancelled orders are dropped; returned orders count as activity (the customer
-- came back) but contribute $0 revenue.
SELECT status,
       COUNT(*) AS orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_orders
FROM orders
GROUP BY status
ORDER BY orders DESC;


-- name: dq_first_order_vs_signup
-- Does every customer's first order fall on their signup date? If not, cohort
-- assignment (by first order month) and signup month would disagree.
WITH first_orders AS (
    SELECT customer_id, MIN(order_date) AS first_order_date
    FROM orders
    GROUP BY customer_id
)
SELECT SUM(CASE WHEN f.first_order_date =  c.signup_date THEN 1 ELSE 0 END) AS matches,
       SUM(CASE WHEN f.first_order_date <> c.signup_date THEN 1 ELSE 0 END) AS mismatches,
       SUM(CASE WHEN f.customer_id IS NULL THEN 1 ELSE 0 END)               AS customers_without_orders
FROM customers c
LEFT JOIN first_orders f ON f.customer_id = c.customer_id;
