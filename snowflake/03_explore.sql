-- =====================================================================
-- 03_explore.sql  |  Snowflake features worth showing off after dbt build
-- =====================================================================
USE WAREHOUSE TRANSFORM_WH;
USE DATABASE BANKING;

-- Time Travel: see the fraud mart as it was 10 minutes ago
SELECT COUNT(*) FROM MARTS.MART_FRAUD_ALERTS AT (OFFSET => -60 * 10);

-- Zero-copy clone: an instant, free copy of the marts for testing
CREATE OR REPLACE SCHEMA MARTS_DEV CLONE MARTS;

-- Query history: how long did the dbt models take, and what did they scan?
SELECT query_text, total_elapsed_time / 1000 AS seconds, bytes_scanned
FROM TABLE(INFORMATION_SCHEMA.QUERY_HISTORY())
WHERE query_text ILIKE '%MARTS%'
ORDER BY start_time DESC
LIMIT 20;
