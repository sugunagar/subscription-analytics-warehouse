-- Mart MRR must reconcile exactly to int_subscription_months, every month.
select f.month, f.mrr_usd, i.expected_mrr_usd
from {{ ref('fct_monthly_revenue') }} f
join (
    select month, round(sum(monthly_recurring_price_usd), 2) as expected_mrr_usd
    from {{ ref('int_subscription_months') }}
    group by 1
) i on i.month = f.month
where abs(f.mrr_usd - i.expected_mrr_usd) > 0.01
