-- One row per customer, current state as delivered by the source system.
select
    cast(customer_id as integer)        as customer_id,
    trim(first_name)                    as first_name,
    trim(last_name)                     as last_name,
    lower(trim(email))                  as email,
    trim(city)                          as city,
    upper(trim(country_code))           as country_code,
    lower(trim(risk_tier))              as risk_tier,
    cast(customer_since as date)        as customer_since,
    cast(updated_at as timestamp)       as updated_at
from {{ source('core_banking', 'customers') }}
