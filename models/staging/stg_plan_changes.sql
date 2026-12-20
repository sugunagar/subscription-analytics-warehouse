-- Billing event log of plan changes with effective dates. This feeds MRR
-- history. It is NOT what the snapshot watches: the snapshot watches the
-- overwriting current-state table (see snapshots/snap_subscription_plan.sql).
select
    subscription_id,
    customer_id,
    cast(effective_date as date) as effective_date,
    trim(old_plan_name) as old_plan_name,
    trim(new_plan_name) as new_plan_name
from {{ source('raw', 'raw_plan_changes') }}
