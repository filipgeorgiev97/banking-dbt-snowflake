-- Rule-based fraud screening. Each rule is a boolean flag; the risk score
-- is the number of rules a transaction breaks. Only flagged rows are kept.
--
--   rule_rapid_burst      4+ card payments on one account within 15 minutes
--   rule_amount_spike     > 10x the account's average of its last 30 payments (and > 1,500 EUR)
--   rule_foreign_online   online payment abroad above 2,000 EUR
with features as (
    select * from {{ ref('int_transaction_features') }}
),

flagged as (
    select
        transaction_id,
        account_id,
        customer_id,
        transaction_ts,
        merchant_name,
        merchant_category,
        transaction_country,
        channel,
        amount_eur,
        round(avg_prev_30_payments_eur, 2) as avg_prev_30_payments_eur,
        coalesce(minutes_since_3_payments_ago <= 15, false)                     as rule_rapid_burst,
        coalesce(n_prev_payments >= 10
                 and amount_eur > 1500
                 and amount_eur > 10 * avg_prev_30_payments_eur, false)          as rule_amount_spike,
        coalesce(is_foreign and channel = 'online' and amount_eur > 2000, false) as rule_foreign_online
    from features
)

select
    f.*,
    (case when rule_rapid_burst    then 1 else 0 end
   + case when rule_amount_spike   then 1 else 0 end
   + case when rule_foreign_online then 1 else 0 end) as risk_score,
    c.risk_tier as customer_risk_tier
from flagged f
join {{ ref('dim_customers') }} c on c.customer_id = f.customer_id
where rule_rapid_burst or rule_amount_spike or rule_foreign_online
