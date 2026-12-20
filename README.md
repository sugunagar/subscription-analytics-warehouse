# Subscription Analytics Warehouse — SQL + dbt

[![dbt build](https://github.com/sugunagar/subscription-analytics-warehouse/actions/workflows/dbt.yml/badge.svg)](https://github.com/sugunagar/subscription-analytics-warehouse/actions/workflows/dbt.yml)

**Showcase dashboard:** https://sugunagar.github.io/subscription-analytics-warehouse/dashboard/  
*(Static showcase page built from the dbt marts — the project itself is the SQL/dbt warehouse underneath.)*

A small analytics warehouse that turns messy raw subscription data into
tested, documented KPI tables. Dashboards prove you can *show* data; this
project proves the layer underneath — clean tables, one definition per
KPI, and tests that fail loudly before a manager sees a wrong number.

> **Honesty note:** all data is 100% synthetic, generated locally
> (`scripts/generate_data.py`, seed 42). This is a portfolio project on
> dbt Core + DuckDB, not a production system and not employer data.

## Headline numbers (audited, see `docs/audit.md`)

- 1,200 customers, 1,225 subscription spells (25 reactivations), Jan 2025 – Nov 2026
- Nov 2026: **989 active customers, MRR $21,492.40, cash collected $24,541.85, ARPU $21.73**
- Churned spells: 236 (177 voluntary, 59 involuntary), MRR lost $4,456.91
- 134 failed payments recovered inside the 60-day grace window (no churn row)
- Snapshot history: 1,138 rows / 1,084 subscriptions, 54 with plan/status changes
- **16 models + 1 snapshot + 1 seed, 56 data tests, all passing**

## The one idea to remember: MRR ≠ cash

- **MRR** = contracted recurring plan price of subscriptions active at
  month-end, from `int_subscription_months` (annual price / 12, recurring
  discounts in; tax, refunds, failed payments and retries out).
- **Cash collected** = successful payments minus refunds in the month,
  from `stg_payments`. Lumpy, because annual renewals land here.

My first draft labelled cash as MRR. Annual plans and payment retries
break that definition, so the two are separate columns, defined in
`docs/kpi_definitions.md` before the code that implements them.

## Architecture (16 models + 1 snapshot)

```
RAW (7 sources, loaded as-is)          STAGING (6 views)        INTERMEDIATE (4 views)              MARTS (6 tables)
raw_customers            ───────────►  stg_customers      ──►   int_customer_spells          ──►    fct_churn, dim_customers
raw_subscriptions        ───────────►  stg_subscriptions  ──►   int_subscription_months      ──►    fct_monthly_revenue ◄── stg_payments
raw_payments             ───────────►  stg_payments       ─────────────────────────────────────►  (cash) + dim_customers (LTV)
raw_usage_events         ───────────►  stg_usage_events   ──►   int_customer_usage           ──►    fct_product_usage
raw_plan_changes         ───────────►  stg_plan_changes   ──►   (feeds int_subscription_months)     fct_cohort_retention
raw_cancellations        ───────────►  stg_cancellations
current_subscription_state ──► snap_subscription_plan (SCD2) ────────────────────────────────►    dim_customer_plan_history
seed: plan_prices ───────────────────► (feeds int_subscription_months)
```

Lineage detail that matters: `fct_monthly_revenue` reads
**`int_subscription_months` (MRR) + `stg_payments` (cash)**. There is no
`int_customer_payments` model. An optional chart page is declared as a dbt
**exposure** (`subscription_kpi_chart_page`) so lineage reaches the
dashboard layer.

| Layer | Models | One job |
|---|---|---|
| Staging (6) | `stg_customers`, `stg_subscriptions`, `stg_payments`, `stg_usage_events`, `stg_plan_changes`, `stg_cancellations` | Rename, type, parse dates, dedupe, standardise statuses. No joins. |
| Intermediate (4) | `int_customer_spells`, `int_subscription_months`, `int_payment_recovery`, `int_customer_usage` | Business logic: spells/reactivation, active months + recurring price, 60-day recovery, monthly usage. |
| Marts (6) | `fct_monthly_revenue`, `fct_churn`, `dim_customers`, `fct_cohort_retention`, `dim_customer_plan_history`, `fct_product_usage` | Final KPI tables a dashboard or analyst uses directly. |
| Snapshot (1) | `snap_subscription_plan` | SCD Type 2 history of the overwriting current-state table. |
| Seed (1) | `plan_prices` | Plan list prices (monthly/annual). |

## Churn and reactivation rules (tested, not just documented)

- **Cancel date ≠ churn month.** Cancel requested Jan 15, paid through
  Jan 31 → active at Jan month-end, churn month = February.
- **Involuntary:** payment fails, 60-day grace; churn month = month the
  grace expires. **Recovered inside 60 days = never churned**, no churn
  row (`tests/assert_recovered_no_churn.sql`).
- **Reactivation:** same `customer_id`, new `subscription_id`, next spell
  number (`tests/assert_one_subscription_per_spell.sql`), original signup
  cohort, lifetime value across spells.

## Snapshot: how the SCD2 history is real

`raw_plan_changes` is a billing **event log** — it already has history and
feeds MRR. Snapshotting it would be wrong. The snapshot instead watches
`current_subscription_state`, the operational table that **overwrites**
each subscription's current plan/status (`updated_at` = when that row last
changed). A snapshot only captures changes *between runs*, so the build
loads it twice with changing data:

```bash
python scripts/load_raw.py 1   # current state as of 2026-06-30
dbt snapshot --profiles-dir .  # capture load 1
python scripts/load_raw.py 2   # table overwritten: state as of 2026-11-30
dbt build --profiles-dir .     # snapshot again -> SCD2 history + models + tests
```

## Run it (3 commands)

```bash
python3 -m venv .venv && .venv/bin/pip install dbt-duckdb
bash scripts/run_build.sh      # generate, two-load snapshot, dbt build
.venv/bin/dbt docs generate --profiles-dir . && .venv/bin/dbt docs serve --profiles-dir .
```

CI (`.github/workflows/dbt.yml`) runs the same sequence — generate,
load 1, snapshot, load 2, `dbt build` — on every push and pull request.

## Tests (56)

Unique/not-null keys, relationships, accepted values, plus singular tests:
MRR and cash reconciliation marts→staging, recovered-payment-no-churn,
one subscription per spell, no churn before signup, churn-month rule,
snapshot integrity (one current row, valid windows), non-negative MRR.

## Docs

- `docs/kpi_definitions.md` — definitions written before code
- `docs/audit.md` — three KPIs traced back to raw rows with real numbers
- `docs/how_to_explain.md` — 60-second interview version + likely questions

## Limitations

Synthetic data with simplified behaviour (no proration on plan change, no
tax variation, monthly/annual billing only); DuckDB locally — moving to
Snowflake is mostly a profile/connection change as the SQL is portable.
The optional chart page is declared as an exposure but not built; the
warehouse is the project.
