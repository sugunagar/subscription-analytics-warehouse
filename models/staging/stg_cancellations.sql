select
    subscription_id,
    customer_id,
    cast(cancel_requested_date as date) as cancel_requested_date,
    cast(paid_through_date as date) as paid_through_date,
    lower(trim(cancellation_reason)) as cancellation_reason
from {{ source('raw', 'raw_cancellations') }}
