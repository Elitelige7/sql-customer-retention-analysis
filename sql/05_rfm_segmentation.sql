-- =====================================================================================
-- 05_rfm_segmentation.sql
-- Segment customers by Recency, Frequency and Monetary value so marketing can treat
-- them differently (win back, reward, upsell...).
-- Concepts: NTILE() quantile scoring, CASE-based scoring, layered CTEs, share-of-total
-- with SUM() OVER ().
--
-- A design choice worth noting:
--   Recency and monetary value are spread out, so NTILE(5) splits them into even
--   quintiles. Frequency is not: most customers have exactly 1 order. NTILE would
--   split those identical one-order customers across several scores at random, so
--   frequency is scored with fixed thresholds instead.
-- =====================================================================================


-- name: rfm_segment_summary
WITH params AS (SELECT '2025-12-31' AS as_of),
customer_stats AS (
    SELECT customer_id,
           CAST(julianday((SELECT as_of FROM params)) - julianday(MAX(order_date)) AS INTEGER) AS recency_days,
           COUNT(*)                   AS frequency,
           ROUND(SUM(net_revenue), 2) AS monetary
    FROM v_orders
    GROUP BY customer_id
),
scored AS (
    SELECT *,
           NTILE(5) OVER (ORDER BY recency_days DESC) AS r_score,   -- most recent = 5
           CASE WHEN frequency = 1 THEN 1
                WHEN frequency = 2 THEN 2
                WHEN frequency = 3 THEN 3
                WHEN frequency <= 5 THEN 4
                ELSE 5 END                           AS f_score,
           NTILE(5) OVER (ORDER BY monetary)          AS m_score    -- highest spend = 5
    FROM customer_stats
),
segmented AS (
    SELECT *,
           CASE
               WHEN r_score >= 4 AND f_score >= 4 THEN 'Champions'
               WHEN r_score >= 3 AND f_score >= 3 THEN 'Loyal'
               WHEN r_score <= 2 AND f_score >= 3 THEN 'At Risk'
               WHEN r_score >= 3 AND f_score = 2  THEN 'Promising'
               WHEN r_score >= 4 AND f_score = 1  THEN 'New'
               WHEN r_score <= 2 AND f_score = 2  THEN 'Lapsing'
               ELSE 'One-and-Done'
           END AS segment
    FROM scored
)
SELECT segment,
       COUNT(*)                                                  AS customers,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)         AS pct_customers,
       ROUND(SUM(monetary), 0)                                   AS revenue,
       ROUND(100.0 * SUM(monetary) / SUM(SUM(monetary)) OVER (), 1) AS pct_revenue,
       ROUND(AVG(recency_days), 0)                               AS avg_recency_days,
       ROUND(AVG(frequency), 2)                                  AS avg_orders,
       ROUND(AVG(monetary), 2)                                   AS avg_lifetime_revenue
FROM segmented
GROUP BY segment
ORDER BY revenue DESC;


-- name: rfm_score_grid
-- Customer counts for every Recency x Frequency combination, to sanity-check the
-- segment boundaries above.
WITH params AS (SELECT '2025-12-31' AS as_of),
customer_stats AS (
    SELECT customer_id,
           CAST(julianday((SELECT as_of FROM params)) - julianday(MAX(order_date)) AS INTEGER) AS recency_days,
           COUNT(*) AS frequency
    FROM v_orders
    GROUP BY customer_id
),
scored AS (
    SELECT NTILE(5) OVER (ORDER BY recency_days DESC) AS r_score,
           CASE WHEN frequency = 1 THEN 1 WHEN frequency = 2 THEN 2 WHEN frequency = 3 THEN 3
                WHEN frequency <= 5 THEN 4 ELSE 5 END AS f_score
    FROM customer_stats
)
SELECT r_score,
       SUM(f_score = 1) AS f1,
       SUM(f_score = 2) AS f2,
       SUM(f_score = 3) AS f3,
       SUM(f_score = 4) AS f4,
       SUM(f_score = 5) AS f5
FROM scored
GROUP BY r_score
ORDER BY r_score DESC;
