# KPI definitions (written before the code)

These rules are implemented in the models and protected by tests. If a
definition changes, change this file first, then the code, then the tests.

## MRR (`mrr_usd`)
Sum of **monthly recurring plan price** for subscriptions active at
month-end, from `int_subscription_months`. Annual plans are normalised to
annual price / 12. Recurring discounts are included. Tax, one-off charges,
refunds, failed payments and retries are excluded. MRR is contracted
recurring value, not money received.

## Cash collected (`cash_collected_usd`)
Successful payments minus refunds, by payment month, from `stg_payments`.
It is lumpy: annual renewals, tax and payment retries land here. **Cash is
never called MRR or revenue without a label.** (My first draft labelled
cash as MRR; separating them is the point of this project.)

## Active
A subscription is active at month-end if it has started and its effective
end date has not passed: paid-through date for voluntary cancellations,
grace end date while an involuntary failure is in its 60-day grace window.

## Cancel date vs paid-through date
`cancel_requested_date` is the day the customer clicked cancel.
`paid_through_date` is the end of the last paid period; access continues
until then. Example: cancel on Jan 15, paid through Jan 31 -> active at
Jan month-end, churn month is **February**.

## Churn
- **Voluntary:** churn month = first month not active at month-end
  (the month after the paid-through month).
- **Involuntary:** payment fails and no successful payment arrives within
  a 60-day grace period. Churn month = month the grace period expires.
- **Recovered payment:** success inside the 60 days means never churned.
  No churn row, no reactivation row. (Tested:
  `tests/assert_recovered_no_churn.sql`.)

## Reactivation, cohort, LTV
A new subscription after churn keeps the same `customer_id`, gets a new
`subscription_id` and the next spell number, and is counted as reactivated,
never as a new customer. Cohort stays the original signup month. Lifetime
value (`lifetime_cash_usd`) adds cash across all spells.

## Plan history (SCD Type 2)
`raw_plan_changes` is a billing event log with effective dates; it feeds
MRR history. The operational `current_subscription_state` table overwrites
the current plan and keeps no history, so `snap_subscription_plan` (dbt
snapshot, timestamp strategy on `updated_at`) captures it between loads.
`dim_customer_plan_history` answers "what plan and price on a past date?".
