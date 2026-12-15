-- =====================================================================
-- 01_setup.sql  |  One-time Snowflake setup (run as ACCOUNTADMIN)
-- Creates a small, cost-controlled environment for the project:
--   warehouse  TRANSFORM_WH  (X-Small, auto-suspends after 60 seconds)
--   database   BANKING with schemas RAW, STAGING, INTERMEDIATE, MARTS, ...
--   role       TRANSFORMER  (least privilege: only what dbt needs)
--   resource monitor that suspends the warehouse after 10 credits/month
-- =====================================================================
USE ROLE ACCOUNTADMIN;

-- ---- cost control ------------------------------------------------------
CREATE RESOURCE MONITOR IF NOT EXISTS banking_monthly_limit
  WITH CREDIT_QUOTA = 10
  FREQUENCY = MONTHLY
  START_TIMESTAMP = IMMEDIATELY
  TRIGGERS ON 80 PERCENT DO NOTIFY
           ON 100 PERCENT DO SUSPEND;

-- ---- compute -----------------------------------------------------------
CREATE WAREHOUSE IF NOT EXISTS TRANSFORM_WH
  WAREHOUSE_SIZE = 'XSMALL'
  AUTO_SUSPEND = 60          -- seconds of inactivity before it stops billing
  AUTO_RESUME = TRUE
  INITIALLY_SUSPENDED = TRUE
  RESOURCE_MONITOR = banking_monthly_limit;

-- ---- storage -----------------------------------------------------------
CREATE DATABASE IF NOT EXISTS BANKING;
CREATE SCHEMA IF NOT EXISTS BANKING.RAW;

-- ---- access control (RBAC) ---------------------------------------------
CREATE ROLE IF NOT EXISTS TRANSFORMER;
GRANT USAGE   ON WAREHOUSE TRANSFORM_WH TO ROLE TRANSFORMER;
GRANT USAGE, CREATE SCHEMA ON DATABASE BANKING TO ROLE TRANSFORMER;
GRANT USAGE   ON SCHEMA BANKING.RAW TO ROLE TRANSFORMER;
GRANT SELECT  ON ALL TABLES    IN SCHEMA BANKING.RAW TO ROLE TRANSFORMER;
GRANT SELECT  ON FUTURE TABLES IN SCHEMA BANKING.RAW TO ROLE TRANSFORMER;
SET my_user = CURRENT_USER();
GRANT ROLE TRANSFORMER TO USER IDENTIFIER($my_user);
