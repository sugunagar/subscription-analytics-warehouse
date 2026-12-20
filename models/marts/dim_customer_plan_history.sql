-- SCD Type 2 plan history from the dbt snapshot of the overwriting
-- current-state table. Answers: what plan/price did this subscription
-- have on a past date?
select
    subscription_id,
    customer_id,
    plan_name,
    billing_period,
    monthly_recurring_price_usd,
    subscription_status,
    dbt_valid_from::date as valid_from,
    dbt_valid_to::date as valid_to,
    dbt_valid_to is null as is_current
from {{ ref('snap_subscription_plan') }}
