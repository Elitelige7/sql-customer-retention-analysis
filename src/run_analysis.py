"""
Run every named SQL query, save the results, and draw the charts.

    python src/run_analysis.py

Each SQL file in sql/ can hold several queries. A query starts with a comment line
"-- name: <query_name>" and its result is written to outputs/<query_name>.csv.
Keeping the SQL in .sql files (not strings inside Python) means the queries can be
read, reviewed and run in any SQL client on their own.
"""

import re
import sqlite3
from pathlib import Path

import pandas as pd

from build_database import DB_PATH, build
from charts import make_all_charts

ROOT = Path(__file__).resolve().parents[1]
SQL_DIR = ROOT / "sql"
OUT_DIR = ROOT / "outputs"

ANALYSIS_FILES = [
    "01_data_quality_checks.sql",
    "03_revenue_trends.sql",
    "04_cohort_retention.sql",
    "05_rfm_segmentation.sql",
    "06_channel_unit_economics.sql",
    "07_product_performance.sql",
]

NAME_RE = re.compile(r"^--\s*name:\s*(\w+)\s*$", re.MULTILINE)


def parse_named_queries(sql_text: str) -> dict[str, str]:
    """Split a .sql file into {query_name: sql} using '-- name:' markers."""
    parts = NAME_RE.split(sql_text)
    # parts = [preamble, name1, body1, name2, body2, ...]
    return {name: body.strip().rstrip(";") for name, body in zip(parts[1::2], parts[2::2])}


def run_queries(conn: sqlite3.Connection) -> dict[str, pd.DataFrame]:
    OUT_DIR.mkdir(exist_ok=True)
    results = {}
    for file_name in ANALYSIS_FILES:
        queries = parse_named_queries((SQL_DIR / file_name).read_text())
        for name, sql in queries.items():
            df = pd.read_sql_query(sql, conn)
            df.to_csv(OUT_DIR / f"{name}.csv", index=False)
            results[name] = df
            print(f"{file_name:<32} {name:<32} {len(df):>5} rows")
    return results


def main() -> None:
    if not DB_PATH.exists():
        build()
    with sqlite3.connect(DB_PATH) as conn:
        results = run_queries(conn)
    make_all_charts(results)


if __name__ == "__main__":
    main()
