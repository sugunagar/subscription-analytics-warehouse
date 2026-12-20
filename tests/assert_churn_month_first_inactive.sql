-- Voluntary churn month must be the month after paid_through_date's month
-- (cancel Jan 15, paid through Jan 31 -> churn month February), and
-- involuntary churn month must be the month the 60-day grace expires.
select subscription_id, end_reason, paid_through_date, grace_end_date, churn_month
from {{ ref('int_customer_spells') }}
where (end_reason = 'voluntary'
       and churn_month <> (date_trunc('month', paid_through_date) + interval 1 month)::date)
   or (end_reason = 'involuntary'
       and churn_month <> date_trunc('month', grace_end_date + 1)::date)
