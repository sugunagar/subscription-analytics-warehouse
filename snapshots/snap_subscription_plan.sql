{% snapshot snap_subscription_plan %}
{{
    config(
        unique_key='subscription_id',
        strategy='timestamp',
        updated_at='updated_at',
        invalidate_hard_deletes=true
    )
}}
-- Watches the operational CURRENT-STATE table, which overwrites each
-- subscription's current plan/status and keeps no history of its own.
-- updated_at is when that row last changed in the source system.
-- History exists only because this snapshot runs between overwrites:
-- load 1 -> dbt snapshot -> load 2 overwrites -> dbt snapshot again.
-- (The raw_plan_changes event log is a different thing: it feeds billing
-- MRR history in int_subscription_months. Snapshotting an event log would
-- be wrong; it already has history.)
select
    subscription_id,
    customer_id,
    trim(plan_name) as plan_name,
    lower(trim(billing_period)) as billing_period,
    cast(monthly_recurring_price_usd as double) as monthly_recurring_price_usd,
    lower(trim(subscription_status)) as subscription_status,
    cast(updated_at as date) as updated_at
from {{ source('raw', 'current_subscription_state') }}
{% endsnapshot %}
