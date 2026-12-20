-- Retention by original signup cohort. A reactivated customer counts in
-- their original cohort, never as a new customer in the return month.
with cohorts as (
    select signup_month as cohort_month, count(*) as cohort_customers
    from {{ ref('stg_customers') }}
    group by 1
),
retained as (
    select
        c.signup_month as cohort_month,
        datediff('month', c.signup_month, ism.month) as months_since_signup,
        count(distinct ism.customer_id) as retained_customers
    from {{ ref('int_subscription_months') }} ism
    join {{ ref('stg_customers') }} c on c.customer_id = ism.customer_id
    group by 1, 2
)
select
    r.cohort_month,
    r.months_since_signup,
    co.cohort_customers,
    r.retained_customers,
    round(r.retained_customers * 100.0 / co.cohort_customers, 2) as retention_pct
from retained r
join cohorts co on co.cohort_month = r.cohort_month
where r.months_since_signup >= 0
order by 1, 2
