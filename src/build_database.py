"""
Build the SQLite database from the raw CSVs.

    python src/build_database.py

Creates data/lumen_home.db (not committed; rebuild it any time) with the tables from
sql/00_schema.sql and the cleaning views from sql/02_clean_views.sql.
"""

import sqlite3
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw"
DB_PATH = ROOT / "data" / "lumen_home.db"
SQL_DIR = ROOT / "sql"

# Load order matters only for readability; SQLite doesn't enforce FKs unless asked.
TABLES = ["customers", "products", "orders", "order_items", "marketing_spend"]


def build(db_path: Path = DB_PATH) -> Path:
    db_path.parent.mkdir(parents=True, exist_ok=True)
    with sqlite3.connect(db_path) as conn:
        conn.executescript((SQL_DIR / "00_schema.sql").read_text())
        for table in TABLES:
            df = pd.read_csv(RAW / f"{table}.csv")
            # Insert into the tables created by the schema (if_exists="append") so the
            # column types, keys and CHECK constraints defined there are kept.
            df.to_sql(table, conn, if_exists="append", index=False)
            print(f"loaded {table:<16} {len(df):>7,} rows")
        conn.executescript((SQL_DIR / "02_clean_views.sql").read_text())
    print(f"database ready: {db_path.relative_to(ROOT)}")
    return db_path


if __name__ == "__main__":
    build()
