-- The data generator plants card-testing bursts. If the burst rule finds
-- nothing at all, the rule (or the data) is broken.
select 'no rapid-burst alerts found' as problem
where not exists (select 1 from {{ ref('mart_fraud_alerts') }} where rule_rapid_burst)
