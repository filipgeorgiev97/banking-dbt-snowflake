{#-
  Incremental fact table: on the first run it is built from all history;
  on later runs only transactions from the last 3 days onwards (relative to
  what is already loaded) are processed and upserted on transaction_id.
  The 3-day look-back catches late-arriving records.
  Snowflake uses MERGE, DuckDB uses delete+insert - same result.
-#}
{{
    config(
        materialized = 'incremental',
        unique_key = 'transaction_id',
        incremental_strategy = ('merge' if target.type == 'snowflake' else 'delete+insert'),
        on_schema_change = 'append_new_columns'
    )
}}

select
    *,
    current_timestamp as _dbt_loaded_at
from {{ ref('int_transactions_enriched') }}

{% if is_incremental() %}
where transaction_ts >= (
    select {{ dbt.dateadd('day', -3, 'max(transaction_ts)') }} from {{ this }}
)
{% endif %}
