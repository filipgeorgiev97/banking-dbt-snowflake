-- One row per customer per month: how much came in, went out, and where it went.
select
    customer_id,
    cast({{ dbt.date_trunc('month', 'transaction_date') }} as date)               as month,
    sum(case when direction = 'credit' then amount_eur else 0 end)                as money_in_eur,
    sum(case when direction = 'debit'  then amount_eur else 0 end)                as money_out_eur,
    sum(signed_amount_eur)                                                        as net_savings_eur,
    sum(case when transaction_type = 'card_payment' then 1 else 0 end)            as n_card_payments,
    sum(case when transaction_type = 'atm_withdrawal' then 1 else 0 end)          as n_atm_withdrawals,
    count(distinct merchant_id)                                                   as n_distinct_merchants,
    round(100.0 * sum(case when is_foreign and direction = 'debit' then amount_eur else 0 end)
          / nullif(sum(case when direction = 'debit' then amount_eur else 0 end), 0), 1)
                                                                                  as foreign_spend_pct
from {{ ref('fct_transactions') }}
group by 1, 2
