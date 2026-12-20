-- One row per subscription spell, with churn derived from the written rules
-- (docs/kpi_definitions.md):
--   voluntary   : cancel requested mid-month, access until paid_through_date
--                 (end of paid period). Churn month = first month the
--                 customer is not active at month-end.
--                 Example: cancel Jan 15, paid through Jan 31 -> active at
--                 Jan month-end, churn month = February.
--   involuntary : payment failed, 60-day grace. Churn month = month the
--                 grace period expires (first month not active at month-end).
--   reactivation: a later spell keeps the same customer_id, gets a new
--                 subscription_id and spell_number > 1. Never a new customer.
with spells as (
    select
        *,
        row_number() over (
            partition by customer_id order by start_date, subscription_id
        ) as spell_number
    from {{ ref('stg_subscriptions') }}
)
select
    subscription_id,
    customer_id,
    spell_number,
    spell_number > 1 as is_reactivation,
    initial_plan_name,
    billing_period,
    recurring_discount_pct,
    start_date,
    cancel_requested_date,
    paid_through_date,
    grace_end_date,
    end_reason,
    case
        when end_reason = 'voluntary' then paid_through_date
        when end_reason = 'involuntary' then grace_end_date
    end as effective_end_date,
    case
        when end_reason = 'voluntary' then paid_through_date + 1
        when end_reason = 'involuntary' then grace_end_date + 1
    end as churn_date,
    case
        when end_reason is not null
        then date_trunc('month',
            (case when end_reason = 'voluntary' then paid_through_date
                  else grace_end_date end) + 1)::date
    end as churn_month
from spells
