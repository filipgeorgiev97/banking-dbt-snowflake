select
    a.account_id,
    a.customer_id,
    a.account_type,
    a.opened_at,
    a.opening_balance,
    a.currency,
    a.home_country
from {{ ref('stg_accounts') }} a
