"""
Simulate two days of the pipeline locally (no Snowflake account needed).

  Day 1: first extract  -> full build: seed, snapshot, models, tests
  Day 2: next extract   -> incremental build: only new transactions are
                           processed and changed customers get a new
                           SCD2 version in the snapshot

Usage:  python run_demo.py
"""
import subprocess
import sys
from pathlib import Path

import duckdb

ROOT = Path(__file__).parent
DB = ROOT / "banking.duckdb"


def sh(*cmd):
    print("$", " ".join(cmd))
    subprocess.run(cmd, cwd=ROOT, check=True)


def query(sql):
    with duckdb.connect(str(DB), read_only=True) as con:
        print(con.sql(sql))


if __name__ == "__main__":
    DB.unlink(missing_ok=True)  # start fresh

    print("\n=== DAY 1 ===")
    sh(sys.executable, "data/generate_data.py", "--day", "1")
    sh("dbt", "build", "--profiles-dir", ".")
    query("SELECT COUNT(*) AS transactions, MAX(transaction_ts) AS latest FROM marts.fct_transactions")

    print("\n=== DAY 2 ===")
    sh(sys.executable, "data/generate_data.py", "--day", "2")
    sh("dbt", "build", "--profiles-dir", ".")
    query("SELECT COUNT(*) AS transactions, MAX(transaction_ts) AS latest FROM marts.fct_transactions")

    print("\nCustomers with history in the SCD2 snapshot (old row closed, new row open):")
    query("""
        SELECT customer_id, city, risk_tier, dbt_valid_from, dbt_valid_to
        FROM snapshots.customers_snapshot
        WHERE customer_id IN (SELECT customer_id FROM snapshots.customers_snapshot
                              WHERE dbt_valid_to IS NOT NULL ORDER BY customer_id LIMIT 3)
        ORDER BY customer_id, dbt_valid_from
    """)
    print("\nFraud alerts by rule:")
    query("""
        SELECT rule_rapid_burst, rule_amount_spike, rule_foreign_online, COUNT(*) AS alerts
        FROM marts.mart_fraud_alerts GROUP BY ALL ORDER BY alerts DESC
    """)
