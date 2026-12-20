-- One clean row per customer. Raw has duplicate rows and three date formats.
with deduped as (
    select
        *,
        row_number() over (partition by customer_id order by signup_date) as rn
    from {{ source('raw', 'raw_customers') }}
)
select
    customer_id,
    cast(try_strptime(signup_date, ['%Y-%m-%d', '%m/%d/%Y', '%d-%b-%Y']) as date) as signup_date,
    date_trunc('month', cast(try_strptime(signup_date, ['%Y-%m-%d', '%m/%d/%Y', '%d-%b-%Y']) as date))::date as signup_month,
    trim(region) as region,
    trim(acquisition_channel) as acquisition_channel
from deduped
where rn = 1
