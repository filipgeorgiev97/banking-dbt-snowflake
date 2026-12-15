# Banking Transactions Pipeline: dbt + Snowflake

![dbt CI](../../actions/workflows/ci.yml/badge.svg)

An analytics-engineering project for a retail bank. Daily extracts from a core banking system (customers, accounts, merchants, transactions) go into **Snowflake** and are transformed with **dbt** into tested marts for **balances, customer spending and rule-based fraud detection**.

The same dbt project runs on two targets:

| Target | What it uses | Account needed? |
|---|---|---|
| `dev` (default) | DuckDB file on your laptop | No |
| `snowflake` | A Snowflake account | Yes (a free 30-day trial is enough) |

## Architecture

```mermaid
flowchart LR
    S[Core banking<br/>daily CSV extract] -->|PUT| ST[Snowflake<br/>internal stage]
    ST -->|COPY INTO| RAW[(RAW)]
    RAW --> STG[staging<br/>views: clean + type]
    SEED[seed: fx_rates] --> INT
    STG --> SNAP[snapshot<br/>SCD Type 2 customers]
    STG --> INT[intermediate<br/>enrich + FX to EUR]
    INT --> FCT[fct_transactions<br/>incremental MERGE]
    SNAP --> DIM[dim_customers]
    FCT --> BAL[fct_account_daily_balances]
    FCT --> SUM[mart_customer_monthly_summary]
    FCT --> FEAT[int_transaction_features<br/>window functions] --> FRAUD[mart_fraud_alerts]
```

`dbt docs generate && dbt docs serve` opens an interactive version of this lineage graph.

## What this project demonstrates

| Skill | Where |
|---|---|
| **Snowflake**: warehouse sizing, auto-suspend, resource monitor (cost control), RBAC role, file format, internal stage, `PUT`/`COPY INTO`, load metadata | `snowflake/01_setup.sql`, `02_load_raw.sql` |
| Snowflake Time Travel and Zero-Copy Cloning | `snowflake/03_explore.sql` |
| **dbt** layered modelling: sources → staging → intermediate → marts | `models/` |
| **Incremental model** with `MERGE` and a late-arriving-data look-back window | `models/marts/fct_transactions.sql` |
| **SCD Type 2** history with dbt snapshots | `snapshots/customers_snapshot.yml` |
| Seeds for reference data (monthly FX rates) | `seeds/fx_rates.csv` |
| 33 data tests: built-in (`unique`, `not_null`, `relationships`, `accepted_values`), **custom generic tests**, **singular tests** (balance reconciliation, SCD2 integrity) | `models/**/_*.yml`, `tests/` |
| Cross-database SQL with dbt macros (`dbt.dateadd`, `dbt.datediff`, `dbt.date_trunc`) | intermediate / marts |
| Jinja + macros (custom schema naming) | `macros/` |
| Window functions for behavioural features (`LAG`, rolling `AVG ... ROWS BETWEEN`) | `int_transaction_features.sql` |
| CI: every push builds and tests the project over two simulated days | `.github/workflows/ci.yml` |

## Quick start (local, no account)

```bash
python -m venv .venv && source .venv/bin/activate   # Windows: .venv\Scripts\activate
pip install -r requirements.txt

python run_demo.py      # simulates day 1 (full load) and day 2 (incremental) end to end
```

Or step by step:

```bash
python data/generate_data.py --day 1
dbt build --profiles-dir .          # seed + snapshot + models + tests, in dependency order
python data/generate_data.py --day 2
dbt build --profiles-dir .          # only new transactions processed; changed customers versioned
```

Example output after day 2:

```
Done. PASS=47 WARN=0 ERROR=0 SKIP=0

customer_id │  city   │ risk_tier │   dbt_valid_from    │    dbt_valid_to
         27 │ Madrid  │ medium    │ 2024-01-14 00:00:00 │ 2025-11-24 23:59:00
         27 │ Munich  │ low       │ 2025-11-24 23:59:00 │ NULL
```

## Running on Snowflake

1. Create a free trial at signup.snowflake.com.
2. In a Snowsight worksheet, run `snowflake/01_setup.sql`.
3. Load the data with the [Snowflake CLI](https://docs.snowflake.com/en/developer-guide/snowflake-cli/index) (`snow sql -f snowflake/02_load_raw.sql`), or upload the CSVs to the stage in the UI.
4. Install `dbt-snowflake`, set the environment variables `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER` and `SNOWFLAKE_PASSWORD`, then run:
   ```bash
   dbt build --profiles-dir . --target snowflake
   ```
5. For a local run (the `dev` target), dbt reads the CSVs directly. The `meta.external_location` setting in `models/staging/_sources.yml` handles this, and Snowflake ignores it.

## Fraud rules

| Rule | Logic |
|---|---|
| Rapid burst | 4+ card payments on one account within 15 minutes (typical "card testing") |
| Amount spike | Payment > 10× the account's average of its previous 30 payments and > €1,500 |
| Foreign online | Online payment outside the customer's home country above €2,000 |

The generator plants card-testing bursts followed by a large foreign payment. A singular test (`assert_planted_fraud_is_detected`) fails if the rules stop catching them.

## Project structure

```
├── data/generate_data.py        # synthetic day-1 / day-2 extracts
├── snowflake/                   # Snowflake setup, loading and feature demos
├── seeds/fx_rates.csv           # monthly FX reference data
├── snapshots/                   # SCD2 snapshot of customers
├── models/
│   ├── staging/                 # sources + 1:1 cleaned views
│   ├── intermediate/            # enrichment and feature engineering
│   └── marts/                   # facts, dimensions, business marts
├── tests/                       # custom generic + singular tests
├── macros/                      # schema-naming override
├── profiles.yml                 # dev (DuckDB) and snowflake targets
└── run_demo.py                  # two-day local simulation
```

All data is synthetic.
