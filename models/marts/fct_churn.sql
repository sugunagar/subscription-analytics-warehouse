-- One row per churned spell. churn_month follows docs/kpi_definitions.md:
-- first month the customer is not active at month-end. A recovered payment
-- inside the 60-day grace window produces NO row here (tested).
select
    s.churn_month,
    s.customer_id,
    s.subscription_id,
    s.spell_number,
    s.is_reactivation,
    s.end_reason as churn_type,
    c.region,
    coalesce(last_month.plan_name, s.initial_plan_name) as plan_at_churn,
    coalesce(last_month.monthly_recurring_price_usd, 0) as mrr_lost_usd
from {{ ref('int_customer_spells') }} s
join {{ ref('stg_customers') }} c on c.customer_id = s.customer_id
left join {{ ref('int_subscription_months') }} last_month
  on last_month.subscription_id = s.subscription_id
 and last_month.month = (s.churn_month - interval 1 month)::date
where s.end_reason is not null
  and s.churn_month <= date '2026-11-01'
