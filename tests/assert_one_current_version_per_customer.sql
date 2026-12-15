-- SCD2 integrity: each customer must have exactly one open (current) version.
select customer_id, count(*) as open_versions
from {{ ref('customers_snapshot') }}
where dbt_valid_to is null
group by customer_id
having count(*) <> 1
