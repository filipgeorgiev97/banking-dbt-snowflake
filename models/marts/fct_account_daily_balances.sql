-- End-of-day balance for every account on every day it had activity.
-- Running total = opening balance + cumulative sum of signed amounts.
with daily as (
    select
        account_id,
        transaction_date,
        sum(case when direction = 'credit' then amount_eur else 0 end)  as money_in_eur,
        sum(case when direction = 'debit'  then amount_eur else 0 end)  as money_out_eur,
        sum(signed_amount_eur)                                          as net_flow_eur,
        count(*)                                                        as n_transactions
    from {{ ref('fct_transactions') }}
    group by account_id, transaction_date
)

select
    d.account_id,
    d.transaction_date,
    d.money_in_eur,
    d.money_out_eur,
    d.net_flow_eur,
    d.n_transactions,
    a.opening_balance + sum(d.net_flow_eur) over (
        partition by d.account_id
        order by d.transaction_date
        rows between unbounded preceding and current row
    ) as closing_balance_eur
from daily d
join {{ ref('dim_accounts') }} a on a.account_id = d.account_id
