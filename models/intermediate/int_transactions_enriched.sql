-- Adds everything downstream models need to each transaction:
--   * amount converted to EUR using the monthly FX rate (seed: fx_rates)
--   * direction (credit = money in, debit = money out) and a signed amount
--   * merchant details and the account owner's home country
with transactions as (
    select * from {{ ref('stg_transactions') }}
),

fx as (
    select * from {{ ref('fx_rates') }}
),

accounts as (
    select * from {{ ref('stg_accounts') }}
),

merchants as (
    select * from {{ ref('stg_merchants') }}
)

select
    t.transaction_id,
    t.account_id,
    a.customer_id,
    t.transaction_ts,
    cast(t.transaction_ts as date)                                  as transaction_date,
    t.transaction_type,
    t.channel,
    t.merchant_id,
    m.merchant_name,
    m.merchant_category,
    t.country_code                                                  as transaction_country,
    a.home_country,
    t.country_code <> a.home_country                                as is_foreign,
    t.amount                                                        as amount_original,
    t.currency                                                      as currency_original,
    cast(round(t.amount * fx.rate_to_eur, 2) as decimal(14, 2))     as amount_eur,
    case when t.transaction_type in ('salary', 'transfer_in')
         then 'credit' else 'debit' end                             as direction,
    case when t.transaction_type in ('salary', 'transfer_in')
         then  cast(round(t.amount * fx.rate_to_eur, 2) as decimal(14, 2))
         else -cast(round(t.amount * fx.rate_to_eur, 2) as decimal(14, 2))
    end                                                             as signed_amount_eur
from transactions t
join accounts a
    on t.account_id = a.account_id
left join fx
    on  fx.currency = t.currency
    and fx.rate_month = cast({{ dbt.date_trunc('month', 't.transaction_ts') }} as date)
left join merchants m
    on t.merchant_id = m.merchant_id
