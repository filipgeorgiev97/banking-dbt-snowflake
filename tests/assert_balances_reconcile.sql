-- Reconciliation: each account's last closing balance must equal
-- opening balance + the sum of all its transactions.
with last_balance as (
    select account_id, closing_balance_eur,
           row_number() over (partition by account_id order by transaction_date desc) as rn
    from {{ ref('fct_account_daily_balances') }}
),

expected as (
    select a.account_id, a.opening_balance + sum(t.signed_amount_eur) as expected_balance
    from {{ ref('dim_accounts') }} a
    join {{ ref('fct_transactions') }} t on t.account_id = a.account_id
    group by a.account_id, a.opening_balance
)

select e.account_id, e.expected_balance, l.closing_balance_eur
from expected e
join last_balance l on l.account_id = e.account_id and l.rn = 1
where abs(e.expected_balance - l.closing_balance_eur) > 0.01
