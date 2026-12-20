-- Every failed payment and whether a successful payment for the same
-- subscription arrived inside the 60-day grace window. Recovered inside
-- 60 days = never churned (tested in tests/assert_recovered_no_churn.sql).
select
    f.payment_id as failed_payment_id,
    f.subscription_id,
    f.customer_id,
    f.paid_at as failed_at,
    min(s.paid_at) as recovered_at,
    min(s.paid_at) is not null as recovered_within_60d
from {{ ref('stg_payments') }} f
left join {{ ref('stg_payments') }} s
  on s.subscription_id = f.subscription_id
 and s.payment_status = 'successful'
 and s.paid_at > f.paid_at
 and s.paid_at <= f.paid_at + 60
where f.payment_status = 'failed'
group by 1, 2, 3, 4
