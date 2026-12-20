-- Usage events. A handful of raw rows have invalid dates; they are dropped
-- here (count is documented in docs/audit.md) rather than guessed.
select
    event_id,
    customer_id,
    subscription_id,
    cast(try_strptime(event_date, ['%Y-%m-%d']) as date) as event_date,
    lower(trim(event_type)) as event_type,
    cast(usage_units as integer) as usage_units
from {{ source('raw', 'raw_usage_events') }}
where try_strptime(event_date, ['%Y-%m-%d']) is not null
