-- Monthly product usage against the active customer base.
with active as (
    select month, count(distinct customer_id) as active_customers
    from {{ ref('int_subscription_months') }}
    group by 1
),
usage as (
    -- usage by customers active at that month-end, so the numerator and
    -- denominator describe the same population
    select
        u.month,
        count(distinct u.customer_id) as customers_with_usage,
        sum(u.usage_units) as total_usage_units
    from {{ ref('int_customer_usage') }} u
    join (select distinct month, customer_id from {{ ref('int_subscription_months') }}) a
      on a.month = u.month and a.customer_id = u.customer_id
    group by 1
)
select
    a.month,
    a.active_customers,
    coalesce(u.customers_with_usage, 0) as customers_with_usage,
    coalesce(u.total_usage_units, 0) as total_usage_units,
    round(coalesce(u.total_usage_units, 0) * 1.0 / nullif(a.active_customers, 0), 2)
        as avg_usage_units_per_active_customer
from active a
left join usage u on u.month = a.month
order by a.month
