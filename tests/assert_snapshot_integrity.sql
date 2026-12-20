-- Snapshot integrity: valid_from before valid_to, and at most one current
-- (open) row per subscription.
select subscription_id, 'invalid validity window' as problem
from {{ ref('snap_subscription_plan') }}
where dbt_valid_to is not null and dbt_valid_to <= dbt_valid_from
union all
select subscription_id, 'multiple current rows' as problem
from {{ ref('snap_subscription_plan') }}
where dbt_valid_to is null
group by 1
having count(*) > 1
