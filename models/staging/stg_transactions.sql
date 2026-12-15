select
    cast(transaction_id as integer)     as transaction_id,
    cast(account_id as integer)         as account_id,
    cast(transaction_ts as timestamp)   as transaction_ts,
    lower(transaction_type)             as transaction_type,
    cast(merchant_id as integer)        as merchant_id,
    cast(amount as decimal(14, 2))      as amount,
    upper(currency)                     as currency,
    upper(country_code)                 as country_code,
    lower(channel)                      as channel
from {{ source('core_banking', 'transactions') }}
