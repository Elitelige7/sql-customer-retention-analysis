-- =====================================================================================
-- 06_channel_unit_economics.sql
-- Which marketing channels bring in customers worth more than they cost?
--   CAC  = marketing spend / new customers acquired (2024)
--   LTV  = average gross profit a customer generates in their first 365 days
--   LTV:CAC above ~3 is a common rule of thumb for a healthy channel
-- Only 2024 customers are used, so everyone has a full 12 months of history.
-- Concepts: joining facts at different grains (customers vs monthly spend),
-- aggregating before joining to avoid fan-out, date-window joins.
-- =====================================================================================


-- name: channel_unit_economics
WITH first_order AS (
    SELECT customer_id, MIN(order_date) AS first_date
    FROM v_orders
    GROUP BY customer_id
),
cohort_2024 AS (
    SELECT f.customer_id, f.first_date, c.acquisition_channel AS channel
    FROM first_order f
    JOIN v_customers c ON c.customer_id = f.customer_id
    WHERE f.first_date BETWEEN '2024-01-01' AND '2024-12-31'
),
customer_value AS (
    -- Each customer's first 365 days. Aggregated per customer first, so the later
    -- join to spend can't multiply rows.
    SELECT k.customer_id,
           k.channel,
           COUNT(o.order_id)   AS orders_12m,
           SUM(o.net_revenue)  AS revenue_12m,
           SUM(o.gross_profit) AS gross_profit_12m
    FROM cohort_2024 k
    JOIN v_orders o
      ON o.customer_id = k.customer_id
     AND julianday(o.order_date) - julianday(k.first_date) < 365
    GROUP BY k.customer_id, k.channel
),
channel_value AS (
    SELECT channel,
           COUNT(*)              AS new_customers,
           AVG(orders_12m)       AS avg_orders_12m,
           AVG(revenue_12m)      AS avg_revenue_12m,
           AVG(gross_profit_12m) AS ltv_12m_gross_profit
    FROM customer_value
    GROUP BY channel
),
channel_spend AS (
    SELECT channel, SUM(spend) AS spend
    FROM marketing_spend
    WHERE month BETWEEN '2024-01' AND '2024-12'
    GROUP BY channel
)
SELECT v.channel,
       v.new_customers,
       ROUND(s.spend, 0)                                    AS spend_2024,
       ROUND(s.spend / v.new_customers, 2)                  AS cac,
       ROUND(v.avg_orders_12m, 2)                           AS avg_orders_12m,
       ROUND(v.avg_revenue_12m, 2)                          AS avg_revenue_12m,
       ROUND(v.ltv_12m_gross_profit, 2)                     AS ltv_12m_gross_profit,
       ROUND(v.ltv_12m_gross_profit / (s.spend / v.new_customers), 2) AS ltv_to_cac
FROM channel_value v
JOIN channel_spend s ON s.channel = v.channel
ORDER BY ltv_to_cac DESC;


-- name: paid_social_holiday_cac
-- Does paid acquisition get more expensive during the holiday rush? CAC for Nov-Dec vs the rest of the year.
WITH first_order AS (
    SELECT customer_id, MIN(order_date) AS first_date
    FROM v_orders
    GROUP BY customer_id
),
acquired AS (
    SELECT c.acquisition_channel AS channel,
           strftime('%Y-%m', f.first_date) AS month,
           COUNT(*) AS new_customers
    FROM first_order f
    JOIN v_customers c ON c.customer_id = f.customer_id
    GROUP BY 1, 2
)
SELECT a.channel,
       CASE WHEN CAST(substr(a.month, 6, 2) AS INTEGER) IN (11, 12)
            THEN 'Nov-Dec' ELSE 'Jan-Oct' END            AS period,
       SUM(a.new_customers)                                AS new_customers,
       ROUND(SUM(s.spend) / SUM(a.new_customers), 2)       AS cac
FROM acquired a
JOIN marketing_spend s ON s.channel = a.channel AND s.month = a.month
WHERE a.channel IN ('Paid Social', 'Paid Search')
GROUP BY a.channel, period
ORDER BY a.channel, period;
