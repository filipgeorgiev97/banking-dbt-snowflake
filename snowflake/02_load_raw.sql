-- =====================================================================
-- 02_load_raw.sql  |  Load the CSV extracts into BANKING.RAW
--
-- Flow:  local CSV --PUT--> internal stage --COPY INTO--> RAW tables
--
-- PUT only works from a client such as SnowSQL or the Snowflake CLI:
--   snow sql -f snowflake/02_load_raw.sql
-- (In the web UI you can instead upload the files to the stage with
--  "Data > Add Data > Load files into a Stage" and run the rest.)
-- =====================================================================
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE TRANSFORM_WH;
USE SCHEMA BANKING.RAW;

CREATE FILE FORMAT IF NOT EXISTS csv_with_header
  TYPE = CSV
  SKIP_HEADER = 1
  FIELD_OPTIONALLY_ENCLOSED_BY = '"'
  EMPTY_FIELD_AS_NULL = TRUE
  NULL_IF = ('', 'NULL');

CREATE STAGE IF NOT EXISTS banking_landing
  FILE_FORMAT = csv_with_header
  COMMENT = 'Landing zone for daily core-banking extracts';

-- ---- raw tables (typed, plus load metadata) -----------------------------
CREATE TABLE IF NOT EXISTS customers (
  customer_id INTEGER, first_name VARCHAR, last_name VARCHAR, email VARCHAR,
  city VARCHAR, country_code VARCHAR(2), risk_tier VARCHAR, customer_since DATE,
  updated_at TIMESTAMP_NTZ,
  _source_file VARCHAR, _loaded_at TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP());

CREATE TABLE IF NOT EXISTS accounts (
  account_id INTEGER, customer_id INTEGER, account_type VARCHAR, opened_at TIMESTAMP_NTZ,
  opening_balance NUMBER(14,2), currency VARCHAR(3), home_country VARCHAR(2),
  _source_file VARCHAR, _loaded_at TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP());

CREATE TABLE IF NOT EXISTS merchants (
  merchant_id INTEGER, merchant_name VARCHAR, category VARCHAR, country_code VARCHAR(2),
  _source_file VARCHAR, _loaded_at TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP());

CREATE TABLE IF NOT EXISTS transactions (
  transaction_id INTEGER, account_id INTEGER, transaction_ts TIMESTAMP_NTZ,
  transaction_type VARCHAR, merchant_id INTEGER, amount NUMBER(14,2), currency VARCHAR(3),
  country_code VARCHAR(2), channel VARCHAR,
  _source_file VARCHAR, _loaded_at TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP());

-- ---- upload (SnowSQL / Snowflake CLI only) ------------------------------
-- Run from the project root. If your client rejects the relative path,
-- use the absolute one, e.g. file:///Users/me/banking-dbt-snowflake/data/raw/*.csv
PUT file://data/raw/*.csv @banking_landing AUTO_COMPRESS = TRUE OVERWRITE = TRUE;

-- ---- load ---------------------------------------------------------------
-- The source sends a FULL extract every day, so reference tables are
-- truncated and reloaded. dbt's incremental model and snapshot take care
-- of history downstream.
TRUNCATE TABLE customers;
TRUNCATE TABLE accounts;
TRUNCATE TABLE merchants;
TRUNCATE TABLE transactions;

COPY INTO customers FROM (
  SELECT t.$1, t.$2, t.$3, t.$4, t.$5, t.$6, t.$7, t.$8, t.$9, METADATA$FILENAME, CURRENT_TIMESTAMP()
  FROM @banking_landing/customers.csv.gz t)
  ON_ERROR = ABORT_STATEMENT FORCE = TRUE;

COPY INTO accounts FROM (
  SELECT t.$1, t.$2, t.$3, t.$4, t.$5, t.$6, t.$7, METADATA$FILENAME, CURRENT_TIMESTAMP()
  FROM @banking_landing/accounts.csv.gz t)
  ON_ERROR = ABORT_STATEMENT FORCE = TRUE;

COPY INTO merchants FROM (
  SELECT t.$1, t.$2, t.$3, t.$4, METADATA$FILENAME, CURRENT_TIMESTAMP()
  FROM @banking_landing/merchants.csv.gz t)
  ON_ERROR = ABORT_STATEMENT FORCE = TRUE;

COPY INTO transactions FROM (
  SELECT t.$1, t.$2, t.$3, t.$4, t.$5, t.$6, t.$7, t.$8, t.$9, METADATA$FILENAME, CURRENT_TIMESTAMP()
  FROM @banking_landing/transactions.csv.gz t)
  ON_ERROR = ABORT_STATEMENT FORCE = TRUE;

-- quick check of what was loaded
SELECT 'customers' AS tbl, COUNT(*) FROM customers UNION ALL
SELECT 'accounts', COUNT(*) FROM accounts UNION ALL
SELECT 'merchants', COUNT(*) FROM merchants UNION ALL
SELECT 'transactions', COUNT(*) FROM transactions;
