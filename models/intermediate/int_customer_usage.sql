-- Monthly product usage per customer.
select
    date_trunc('month', event_date)::date as month,
    customer_id,
    count(*) as usage_events,
    sum(usage_units) as usage_units,
    count(distinct event_date) as active_days
from {{ ref('stg_usage_events') }}
group by 1, 2
