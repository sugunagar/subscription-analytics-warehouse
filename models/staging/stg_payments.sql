-- One row per payment attempt. Raw has duplicate payment_ids and messy
-- status casing. Failed attempts stay: cash logic and recovery tests need them.
with deduped as (
    select
        *,
        row_number() over (partition by payment_id order by paid_at) as rn
    from {{ source('raw', 'raw_payments') }}
)
select
    payment_id,
    subscription_id,
    customer_id,
    cast(try_strptime(paid_at, ['%Y-%m-%d', '%m/%d/%Y']) as date) as paid_at,
    cast(amount_usd as double) as amount_usd,
    lower(trim(payment_status)) as payment_status,
    lower(trim(payment_method)) as payment_method
from deduped
where rn = 1
