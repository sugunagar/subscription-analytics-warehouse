-- Rule: one subscription_id per (customer, spell). Reactivation is a new
-- spell under the same customer_id, never a second row for the same spell.
select customer_id, spell_number, count(*) as subscriptions_in_spell
from {{ ref('int_customer_spells') }}
group by 1, 2
having count(*) > 1
