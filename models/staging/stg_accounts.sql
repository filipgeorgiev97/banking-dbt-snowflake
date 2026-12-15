select
    cast(account_id as integer)              as account_id,
    cast(customer_id as integer)             as customer_id,
    lower(account_type)                      as account_type,
    cast(opened_at as timestamp)             as opened_at,
    cast(opening_balance as decimal(14, 2))  as opening_balance,
    upper(currency)                          as currency,
    upper(home_country)                      as home_country
from {{ source('core_banking', 'accounts') }}
