-- Monthly revenue mart. Two different money concepts, kept separate:
--   mrr_usd            = contracted recurring plan price of subscriptions
--                        active at month-end (from int_subscription_months;
--                        annual / 12, discounts in, tax/refunds/failed out)
--   cash_collected_usd = successful payments minus refunds in the month
--                        (from stg_payments; lumpy because annual renewals
--                        and payment retries land here)
-- Lineage: int_subscription_months + stg_payments -> fct_monthly_revenue.
with months as (
    select month_start::date as month
    from generate_series(date '2025-01-01', date '2026-11-01', interval 1 month) as t(month_start)
),
mrr as (
    select
        month,
        count(distinct customer_id) as active_customers,
        count(*) as active_subscriptions,
        round(sum(monthly_recurring_price_usd), 2) as mrr_usd
    from {{ ref('int_subscription_months') }}
    group by 1
),
cash as (
    select
        date_trunc('month', paid_at)::date as month,
        round(sum(case when payment_status = 'successful' then amount_usd
                       when payment_status = 'refunded' then -amount_usd
                       else 0 end), 2) as cash_collected_usd
    from {{ ref('stg_payments') }}
    group by 1
)
select
    m.month,
    coalesce(mrr.active_customers, 0) as active_customers,
    coalesce(mrr.active_subscriptions, 0) as active_subscriptions,
    coalesce(mrr.mrr_usd, 0) as mrr_usd,
    coalesce(cash.cash_collected_usd, 0) as cash_collected_usd,
    round(coalesce(mrr.mrr_usd, 0) / nullif(mrr.active_customers, 0), 2) as arpu_usd,
    round(
        (coalesce(mrr.mrr_usd, 0) - lag(mrr.mrr_usd) over (order by m.month))
        / nullif(lag(mrr.mrr_usd) over (order by m.month), 0) * 100, 2
    ) as mrr_growth_pct
from months m
left join mrr on mrr.month = m.month
left join cash on cash.month = m.month
order by m.month
