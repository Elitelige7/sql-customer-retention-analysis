# Customer Retention & Revenue Analysis (SQL)

A SQL analysis of two years of orders from **Lumen Home Goods**, a fictional online home-goods store that launched in January 2024. It answers the questions a growth or finance team would ask: *Do customers come back? Which marketing channels pay for themselves? Who are our best customers, and who are we about to lose?*

**Tools:** SQL (SQLite) · Python (pandas, matplotlib) · **Techniques:** CTEs, window functions (`ROW_NUMBER`, `LAG`, `NTILE`, `RANK`, running totals), cohort analysis, RFM segmentation, LTV:CAC unit economics, data-quality auditing

> **About the data:** the dataset is simulated (8,000+ customers, 14,500+ orders), because real customer-level e-commerce data is rarely public. The generator ([`src/generate_data.py`](src/generate_data.py)) is seeded and documented. Because the data is simulated, the findings show the method, not facts about a real company. [More below](#about-the-data).

---

## Business questions

1. How fast is revenue growing, and how much of it comes from **repeat** customers?
2. What share of customers **come back**, and how quickly does that fade?
3. Which **acquisition channels** bring customers worth more than they cost?
4. Do **discounts** and the **holiday rush** bring in customers who stick around?
5. How should marketing **segment** the customer base, and which segments need attention?
6. Which **product categories** are profitable once returns are counted?

## Key findings

| # | Finding | Evidence |
|---|---|---|
| 1 | **Repeat customers now drive half of revenue.** Returning customers' share of revenue grew from 33% in 2024 to 52% in 2025. (Some of that is expected in a store's second year, so the next findings check whether customers really do come back.) | [`03_revenue_trends.sql`](sql/03_revenue_trends.sql) |
| 2 | **Fewer than half of customers ever place a second order.** 43% of 2024 customers ordered again within a year, and half of those who came back did so within 90 days. In any single month, about 11% of a cohort buys again in month 1, falling to under 5% by month 12. | [`04_cohort_retention.sql`](sql/04_cohort_retention.sql) |
| 3 | **Every paid channel misses the 3x LTV:CAC benchmark.** Paid Social returns 1.8x and Paid Search 2.1x. Organic Search (12.5x) and Email/Referral (8.8x) clear it easily. | [`06_channel_unit_economics.sql`](sql/06_channel_unit_economics.sql) |
| 4 | **Discounted first orders produce weaker customers.** 26% of customers whose first order used a discount code ordered again within 180 days, vs. 39% of full-price buyers. | [`04_cohort_retention.sql`](sql/04_cohort_retention.sql) |
| 5 | **Holiday customers cost more and stick less.** Paid Social CAC rises 33% in Nov–Dec ($31 → $41). Holiday cohorts are more discount-driven (51% vs. 31%) and repeat less (20% vs. 22% within 90 days). | [`04`](sql/04_cohort_retention.sql), [`06`](sql/06_channel_unit_economics.sql) |
| 6 | **6% of customers ("Champions") bring in 21% of revenue.** 297 "At Risk" customers, who used to order often but haven't bought in about 13 months on average, averaged $383 in lifetime revenue each. They're the best target for a win-back campaign. | [`05_rfm_segmentation.sql`](sql/05_rfm_segmentation.sql) |
| 7 | **Lighting is the weakest category:** 13% of orders containing lighting are returned, and its margin is only 38%. Bath runs a 58% margin with 6% returns, and Bath first-time buyers come back the most (47% within a year). | [`07_product_performance.sql`](sql/07_product_performance.sql) |

### Revenue: growth increasingly comes from repeat customers
![Monthly revenue split by new vs returning customers](images/monthly_revenue.png)

### Cohort retention: who comes back, month by month
![Cohort retention heat map](images/cohort_retention_heatmap.png)

### Channel unit economics: what a customer is worth vs. what it cost to get them
![LTV vs CAC by channel](images/channel_ltv_vs_cac.png)

| Channel | New customers (2024) | CAC | Orders in first year | 12-mo gross profit (LTV) | LTV:CAC | Repeat within 365 days |
|---|---:|---:|---:|---:|---:|---:|
| Organic Search | 950 | $9.19 | 2.27 | $114.48 | **12.5x** | 48.5% |
| Email/Referral | 408 | $13.45 | 2.53 | $118.07 | **8.8x** | 60.0% |
| Affiliate | 321 | $27.96 | 1.55 | $66.07 | 2.4x | 30.8% |
| Paid Search | 701 | $48.67 | 2.03 | $101.60 | 2.1x | 47.8% |
| Paid Social | 963 | $33.98 | 1.46 | $62.06 | 1.8x | 29.4% |

### RFM segments
![RFM segments](images/rfm_segments.png)

## Recommendations

1. **Shift budget from Paid Social to referral.** Referral customers cost less than half as much to acquire and are twice as likely to come back. Testing a stronger referral incentive is cheap compared with Paid Social's holiday CAC.
2. **Replace "% off your first order" with a second-order offer.** The discount brings in bargain hunters. A credit that unlocks on the *second* purchase rewards exactly the behaviour that's missing.
3. **Put a post-purchase journey in the first 90 days.** Half of the customers who come back within a year do it in that window, so it's when a nudge matters most. Bath and kitchen consumables (the categories with the highest repeat rates) are natural replenishment reminders.
4. **Run a win-back campaign for the 297 "At Risk" customers** before they become "One-and-Done": they've proven they'll spend.
5. **Fix Lighting before promoting it further.** High returns and thin margins suggest a product-page or quality problem (sizing, color accuracy, shipping damage).

---

## Data

Five tables, loaded into SQLite by [`src/build_database.py`](src/build_database.py). `marketing_spend` has no foreign key; it joins to customers on acquisition channel and month.

```mermaid
erDiagram
    customers ||--o{ orders : places
    orders ||--|{ order_items : contains
    products ||--o{ order_items : sold_in

    customers {
        int customer_id PK
        text email
        text signup_date
        text acquisition_channel
        text state
    }
    orders {
        int order_id PK
        int customer_id FK
        text order_date
        text status
        real discount_pct
    }
    order_items {
        int line_id PK
        int order_id FK
        int product_id FK
        int quantity
        real unit_price
    }
    products {
        int product_id PK
        text product_name
        text category
        real unit_price
        real unit_cost
    }
    marketing_spend {
        text month PK
        text channel PK
        real spend
    }
```

### Data quality checks and cleaning decisions

Before any analysis, [`01_data_quality_checks.sql`](sql/01_data_quality_checks.sql) audits the raw tables. The cleaning rules live in one place, the views in [`02_clean_views.sql`](sql/02_clean_views.sql), so every query uses the same definitions.

| Issue found | Size | Decision | Why |
|---|---|---|---|
| Internal QA accounts (`@lumenhome-test.com`) placing $0 test orders | 18 accounts, 96 orders | Excluded (`v_customers`) | Not real customers; they'd inflate order counts and distort retention |
| Order lines recorded twice by a checkout bug | 110 lines, $6,507 of phantom revenue | Collapsed to one line (`v_order_lines`) | Same order, product, quantity and price twice is a duplicate event, not a real purchase |
| Cancelled orders | 233 (1.6%) | Excluded | The sale never happened |
| Returned orders | 995 (6.8%) | Kept as activity, $0 revenue | The customer *did* come back (counts for retention) but the money was refunded |
| Orphan records (lines without orders, etc.) | 0 | None needed | Checked because SQLite doesn't enforce foreign keys by default |

## SQL techniques shown

| Technique | Where |
|---|---|
| CTEs to break logic into readable steps | every file |
| `ROW_NUMBER()` to label first orders and pick the top row per group | `03`, `04`, `07` |
| `LAG()` for month-over-month and year-over-year growth, named `WINDOW` | `03_revenue_trends.sql` |
| Cohort analysis with date arithmetic (`strftime`, `julianday`) | `04_cohort_retention.sql` |
| `NTILE(5)` quintile scoring, and when *not* to use it (heavily tied data) | `05_rfm_segmentation.sql` |
| Share-of-total with `SUM(...) OVER ()` | `05`, `07` |
| Running totals with `ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW` | `07_product_performance.sql` (Pareto) |
| Aggregating before joining to avoid fan-out (double counting) | `06_channel_unit_economics.sql` |
| `EXISTS` subqueries and conditional aggregation (`CASE WHEN` inside `SUM`/`MAX`) | `04` |
| Anti-joins (`LEFT JOIN ... IS NULL`, `NOT EXISTS`) for integrity checks | `01_data_quality_checks.sql` |
| Views to centralise cleaning rules | `02_clean_views.sql` |

### Methodology notes

- **Cohorts** are defined by the month of a customer's first non-cancelled order.
- **Two retention metrics** are used on purpose. *Monthly retention* (the heat map) shows the shape over time but is noisy. *Cumulative repeat rate* ("ordered again within 90/180/365 days") is steadier and better for comparing groups.
- **Only customers who've had the full window are counted.** A customer acquired in December 2025 hasn't had 90 days to come back. Including them would understate repeat rates, so every windowed metric filters on first-order date.
- **LTV** here is 12-month *gross profit* (revenue after discounts and returns, minus product cost), not revenue. Comparing revenue to CAC would overstate how profitable a channel is.
- **RFM frequency** uses fixed thresholds instead of `NTILE`. Since almost two-thirds of customers have exactly one order, `NTILE` would split identical customers into different scores at random.

## Project structure

```
├── data/raw/                 # CSVs (the database is rebuilt from these)
├── sql/
│   ├── 00_schema.sql         # tables, keys, indexes
│   ├── 01_data_quality_checks.sql
│   ├── 02_clean_views.sql    # cleaning rules as views
│   ├── 03_revenue_trends.sql
│   ├── 04_cohort_retention.sql
│   ├── 05_rfm_segmentation.sql
│   ├── 06_channel_unit_economics.sql
│   └── 07_product_performance.sql
├── src/
│   ├── generate_data.py      # creates the simulated dataset (seeded)
│   ├── build_database.py     # CSVs -> SQLite
│   ├── run_analysis.py       # runs every named query -> outputs/*.csv, then charts
│   ├── charts.py
│   └── plot_style.py
├── outputs/                  # query results as CSV
└── images/                   # charts used in this README
```

## How to run

```bash
git clone https://github.com/Elitelige7/sql-customer-retention-analysis.git
cd sql-customer-retention-analysis
pip install -r requirements.txt

python src/build_database.py   # builds data/lumen_home.db
python src/run_analysis.py     # runs all queries, writes outputs/ and images/
```

Every query can also be run on its own in any SQLite client (DB Browser for SQLite, DBeaver, the `sqlite3` CLI) against `data/lumen_home.db`. Each block starts with a `-- name:` comment.

To regenerate the raw data from scratch: `python src/generate_data.py` (same seed, same output).

## About the data

The generator simulates customer behaviour month by month: each customer gets an acquisition channel, an optional first-order discount, a hidden buying rate and a monthly chance of churning, all shaped by assumptions that are written out at the top of [`generate_data.py`](src/generate_data.py). Seasonality (a Black Friday spike), category-level return rates and margins, and marketing spend are included. The data-quality issues were added on purpose so the cleaning step has real work to do.

Because the behaviour rules are designed, some findings reflect those assumptions. The point of the project is the analysis workflow: auditing the data, defining metrics carefully, writing clear SQL and turning results into recommendations. The same SQL would run on a real store's data with the same schema.

## Limitations and next steps

- Marketing spend is monthly per channel, so CAC is an average; campaign-level spend would allow finer attribution.
- LTV uses a 12-month window; a predictive LTV model (e.g. BG/NBD) would estimate value for newer customers too.
- The holiday-cohort gap is partly explained by channel and discount mix. A regression controlling for both would show how much is left over.
- Next step: put the views behind a BI tool (Metabase / Power BI) as a live retention dashboard.
