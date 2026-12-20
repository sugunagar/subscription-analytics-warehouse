select c.customer_id, c.churn_month, cust.signup_month
from {{ ref('fct_churn') }} c
join {{ ref('stg_customers') }} cust on cust.customer_id = c.customer_id
where c.churn_month <= cust.signup_month
