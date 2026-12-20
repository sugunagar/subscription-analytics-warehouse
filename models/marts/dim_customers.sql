-- One trusted row per customer. Reactivated customers stay one row:
-- cohort is the original signup month and lifetime value adds cash
-- across all spells.
with spells as (
    select
        customer_id,
        count(*) as spell_count,
        bool_or(is_reactivation) as has_reactivated,
        bool_or(effective_end_date is null or effective_end_date >= date '2026-11-30')
            as is_active
    from {{ ref('int_customer_spells') }}
    group by 1
),
cash as (
    select
        customer_id,
        round(sum(case when payment_status = 'successful' then amount_usd
                       when payment_status = 'refunded' then -amount_usd
                       else 0 end), 2) as lifetime_cash_usd,
        min(case when payment_status = 'successful' then paid_at end) as first_paid_at,
        max(case when payment_status = 'successful' then paid_at end) as last_paid_at
    from {{ ref('stg_payments') }}
    group by 1
),
latest_plan as (
    select customer_id, plan_name as current_plan_name
    from (
        select *,
               row_number() over (partition by customer_id order by month desc) as rn
        from {{ ref('int_subscription_months') }}
    )
    where rn = 1
)
select
    c.customer_id,
    c.signup_date,
    c.signup_month as cohort_month,
    c.region,
    c.acquisition_channel,
    s.spell_count,
    s.has_reactivated,
    case when s.is_active then 'active' else 'churned' end as customer_status,
    lp.current_plan_name,
    coalesce(cash.lifetime_cash_usd, 0) as lifetime_cash_usd,
    cash.first_paid_at,
    cash.last_paid_at
from {{ ref('stg_customers') }} c
join spells s on s.customer_id = c.customer_id
left join cash on cash.customer_id = c.customer_id
left join latest_plan lp on lp.customer_id = c.customer_id
