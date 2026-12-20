select month, mrr_usd
from {{ ref('fct_monthly_revenue') }}
where mrr_usd < 0
