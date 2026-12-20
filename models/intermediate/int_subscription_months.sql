-- One row per subscription per month where the subscription is active at
-- month-end. This is the MRR backbone: monthly_recurring_price_usd is the
-- contracted plan price for that month (annual price / 12, recurring
-- discount applied, tax excluded). It is NOT cash collected.
with months as (
    select month_start::date as month_start,
           (month_start + interval 1 month - interval 1 day)::date as month_end
    from generate_series(date '2025-01-01', date '2026-11-01', interval 1 month) as t(month_start)
),
active as (
    select
        m.month_start,
        m.month_end,
        s.subscription_id,
        s.customer_id,
        s.spell_number,
        s.billing_period,
        s.recurring_discount_pct,
        coalesce(
            (select pc.new_plan_name
             from {{ ref('stg_plan_changes') }} pc
             where pc.subscription_id = s.subscription_id
               and pc.effective_date <= m.month_end
             order by pc.effective_date desc
             limit 1),
            s.initial_plan_name
        ) as plan_name
    from months m
    join {{ ref('int_customer_spells') }} s
      on s.start_date <= m.month_end
     and (s.effective_end_date is null or s.effective_end_date >= m.month_end)
)
select
    a.month_start as month,
    a.subscription_id,
    a.customer_id,
    a.spell_number,
    a.plan_name,
    a.billing_period,
    round(
        (case when a.billing_period = 'annual'
              then p.annual_price_usd / 12.0
              else p.monthly_price_usd end)
        * (1 - a.recurring_discount_pct / 100.0), 2
    ) as monthly_recurring_price_usd,
    true as is_active_at_month_end
from active a
join {{ ref('plan_prices') }} p on p.plan_name = a.plan_name
