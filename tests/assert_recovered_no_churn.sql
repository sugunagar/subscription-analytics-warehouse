-- Rule: a payment that recovers inside the 60-day grace window means the
-- customer never churned for that failure. No churn row may exist for the
-- subscription with a churn_month on or before the recovery month.
select r.subscription_id, r.failed_at, r.recovered_at, c.churn_month
from {{ ref('int_payment_recovery') }} r
join {{ ref('fct_churn') }} c on c.subscription_id = r.subscription_id
where r.recovered_within_60d
  and c.churn_month <= date_trunc('month', r.recovered_at)::date
