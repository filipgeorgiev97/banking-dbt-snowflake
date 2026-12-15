-- Behavioural features used by the fraud rules. All are computed with
-- window functions over each account's transaction history.
with card_payments as (
    select *
    from {{ ref('fct_transactions') }}
    where transaction_type = 'card_payment'
),

features as (
    select
        *,
        -- timestamp of the 3rd previous card payment on the same account:
        -- if it was only a few minutes ago, there were 4 payments in a burst
        lag(transaction_ts, 3) over (
            partition by account_id order by transaction_ts, transaction_id
        ) as ts_3_payments_ago,

        -- this customer's typical spend: average of the previous 30 payments
        avg(amount_eur) over (
            partition by account_id order by transaction_ts, transaction_id
            rows between 30 preceding and 1 preceding
        ) as avg_prev_30_payments_eur,

        count(*) over (
            partition by account_id order by transaction_ts, transaction_id
            rows between 30 preceding and 1 preceding
        ) as n_prev_payments
    from card_payments
)

select
    *,
    {{ dbt.datediff('ts_3_payments_ago', 'transaction_ts', 'minute') }} as minutes_since_3_payments_ago
from features
