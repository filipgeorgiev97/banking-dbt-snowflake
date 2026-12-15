-- Current view of each customer (taken from the SCD Type 2 snapshot),
-- plus a few lifetime metrics.
with current_customers as (
    select *
    from {{ ref('customers_snapshot') }}
    where dbt_valid_to is null
),

versions as (
    select customer_id, count(*) as n_versions
    from {{ ref('customers_snapshot') }}
    group by customer_id
),

accounts as (
    select customer_id,
           count(*)                                              as n_accounts,
           sum(case when account_type = 'savings' then 1 else 0 end) as n_savings_accounts
    from {{ ref('stg_accounts') }}
    group by customer_id
)

select
    c.customer_id,
    c.first_name || ' ' || c.last_name   as full_name,
    c.email,
    c.city,
    c.country_code,
    c.risk_tier,
    c.customer_since,
    c.dbt_valid_from                     as current_version_since,
    v.n_versions - 1                     as n_profile_changes,
    coalesce(a.n_accounts, 0)            as n_accounts,
    coalesce(a.n_savings_accounts, 0)    as n_savings_accounts
from current_customers c
join versions v on v.customer_id = c.customer_id
left join accounts a on a.customer_id = c.customer_id
