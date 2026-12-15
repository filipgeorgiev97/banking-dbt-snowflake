select
    cast(merchant_id as integer)  as merchant_id,
    trim(merchant_name)           as merchant_name,
    trim(category)                as merchant_category,
    upper(country_code)           as merchant_country
from {{ source('core_banking', 'merchants') }}
