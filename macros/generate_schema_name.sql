{#-
  By default dbt names custom schemas "<target_schema>_<custom_schema>"
  (e.g. ANALYTICS_STAGING). This override uses the custom schema name as-is
  (STAGING, MARTS, ...) which gives cleaner names in Snowflake.
-#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}
        {{ target.schema }}
    {%- else -%}
        {{ custom_schema_name | trim }}
    {%- endif -%}
{%- endmacro %}
