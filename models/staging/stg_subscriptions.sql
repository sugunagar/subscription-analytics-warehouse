-- One row per subscription spell. Dates that drive churn are kept explicit:
-- cancel_requested_date = day the customer clicked cancel
-- paid_through_date     = end of the last paid period (access until here)
-- grace_end_date        = involuntary only, failure date + 60 days
select
    subscription_id,
    customer_id,
    trim(plan_name) as initial_plan_name,
    lower(trim(billing_period)) as billing_period,
    cast(start_date as date) as start_date,
    cast(nullif(cancel_requested_date, '') as date) as cancel_requested_date,
    cast(nullif(paid_through_date, '') as date) as paid_through_date,
    cast(nullif(grace_end_date, '') as date) as grace_end_date,
    nullif(lower(trim(end_reason)), '') as end_reason,
    lower(trim(subscription_status)) as subscription_status,
    cast(recurring_discount_pct as double) as recurring_discount_pct
from {{ source('raw', 'raw_subscriptions') }}
