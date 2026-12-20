"""Load raw CSVs into DuckDB `raw` schema.

Usage:
  python scripts/load_raw.py 1   # all raw tables + current-state load 1
  python scripts/load_raw.py 2   # overwrite ONLY current-state with load 2

The two-step current-state load is what gives the dbt snapshot real history:
snapshot after load 1, overwrite the table with load 2, snapshot again.
All columns land as VARCHAR on purpose — typing/cleaning is staging's job.
"""
import os
import sys

import duckdb

ROOT = os.path.join(os.path.dirname(__file__), "..")
DB = os.path.join(ROOT, "warehouse.duckdb")

RAW_TABLES = ["raw_customers", "raw_subscriptions", "raw_payments",
              "raw_usage_events", "raw_plan_changes", "raw_cancellations"]


def load_csv(con, table, path):
    con.execute(f"create or replace table raw.{table} as "
                f"select * from read_csv_auto(?, header=true, all_varchar=true)", [path])
    n = con.execute(f"select count(*) from raw.{table}").fetchone()[0]
    print(f"raw.{table}: {n} rows")


def main():
    step = sys.argv[1] if len(sys.argv) > 1 else "1"
    con = duckdb.connect(DB)
    con.execute("create schema if not exists raw")
    if step == "1":
        for t in RAW_TABLES:
            load_csv(con, t, os.path.join(ROOT, "data", "raw", f"{t}.csv"))
        load_csv(con, "current_subscription_state",
                 os.path.join(ROOT, "data", "state_loads",
                              "current_subscription_state_load1.csv"))
    elif step == "2":
        load_csv(con, "current_subscription_state",
                 os.path.join(ROOT, "data", "state_loads",
                              "current_subscription_state_load2.csv"))
    else:
        raise SystemExit("usage: load_raw.py 1|2")
    con.close()


if __name__ == "__main__":
    main()
