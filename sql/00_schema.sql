-- =====================================================================================
-- 00_schema.sql
-- Tables for the Lumen Home Goods database (SQLite).
-- Loaded by src/build_database.py. Dates are stored as ISO-8601 text ('YYYY-MM-DD'),
-- which is the SQLite convention and works with date(), strftime() and julianday().
-- =====================================================================================

DROP VIEW IF EXISTS v_order_lines;
DROP VIEW IF EXISTS v_orders;
DROP VIEW IF EXISTS v_customers;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS customers;
DROP TABLE IF EXISTS marketing_spend;

CREATE TABLE customers (
    customer_id         INTEGER PRIMARY KEY,
    email               TEXT    NOT NULL,
    signup_date         TEXT    NOT NULL,
    acquisition_channel TEXT    NOT NULL,
    state               TEXT
);

CREATE TABLE products (
    product_id   INTEGER PRIMARY KEY,
    product_name TEXT    NOT NULL,
    category     TEXT    NOT NULL,
    unit_price   REAL    NOT NULL,   -- current list price
    unit_cost    REAL    NOT NULL    -- landed cost per unit
);

CREATE TABLE orders (
    order_id     INTEGER PRIMARY KEY,
    customer_id  INTEGER NOT NULL REFERENCES customers (customer_id),
    order_date   TEXT    NOT NULL,
    status       TEXT    NOT NULL CHECK (status IN ('completed', 'returned', 'cancelled')),
    discount_pct REAL    NOT NULL DEFAULT 0   -- order-level discount, 0.20 = 20% off
);

CREATE TABLE order_items (
    line_id    INTEGER PRIMARY KEY,
    order_id   INTEGER NOT NULL REFERENCES orders (order_id),
    product_id INTEGER NOT NULL REFERENCES products (product_id),
    quantity   INTEGER NOT NULL,
    unit_price REAL    NOT NULL       -- price actually charged on this line
);

CREATE TABLE marketing_spend (
    month   TEXT NOT NULL,            -- 'YYYY-MM'
    channel TEXT NOT NULL,
    spend   REAL NOT NULL,
    PRIMARY KEY (month, channel)
);

-- Indexes on the columns used in joins and date filters.
CREATE INDEX idx_orders_customer  ON orders (customer_id);
CREATE INDEX idx_orders_date      ON orders (order_date);
CREATE INDEX idx_items_order      ON order_items (order_id);
CREATE INDEX idx_items_product    ON order_items (product_id);
