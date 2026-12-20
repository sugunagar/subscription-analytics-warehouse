-- Mart cash must reconcile to staging payments (successful - refunds).
select f.month, f.cash_collected_usd, p.expected_cash_usd
from {{ ref('fct_monthly_revenue') }} f
join (
    select date_trunc('month', paid_at)::date as month,
           round(sum(case when payment_status = 'successful' then amount_usd
                          when payment_status = 'refunded' then -amount_usd
                          else 0 end), 2) as expected_cash_usd
    from {{ ref('stg_payments') }}
    group by 1
) p on p.month = f.month
where abs(f.cash_collected_usd - p.expected_cash_usd) > 0.01
