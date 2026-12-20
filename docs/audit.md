# Audit — tracing KPIs back to raw rows

Every number below was produced by the local build (`bash scripts/run_build.sh`,
dbt Core + DuckDB) and checked against the raw CSVs in `data/raw/`.
Data is 100% synthetic (seed 42 in `scripts/generate_data.py`).

## 1. One month of MRR vs cash — November 2026

`marts.fct_monthly_revenue` for 2026-11:

| active_customers | mrr_usd | cash_collected_usd | arpu_usd |
|---:|---:|---:|---:|
| 989 | 21,492.40 | 24,541.85 | 21.73 |

MRR traced to `int_subscription_months` (contracted price, annual / 12):

| plan | billing | subscriptions | MRR |
|---|---|---:|---:|
| Basic | annual | 96 | 908.00 |
| Basic | monthly | 295 | 3,363.60 |
| Plus | annual | 86 | 1,685.30 |
| Plus | monthly | 324 | 7,755.00 |
| Premium | annual | 43 | 1,552.50 |
| Premium | monthly | 145 | 6,228.00 |
| **Total** | | **989** | **21,492.40** |

Cash traced to `stg_payments` for November 2026: successful 776 payments =
$24,657.18, refunds 11 = $115.33, failed 37 = $1,818.82 (excluded).
24,657.18 − 115.33 = **24,541.85**. Cash > MRR this month because annual
renewals and tax land in cash, not in MRR. The reverse also happens
(Jan 2025: MRR $839.14 vs cash $2,601.60, driven by annual upfront payments).

Reconciliation is enforced every build by
`tests/assert_mrr_reconciles_to_subscription_months.sql` and
`tests/assert_cash_reconciles_to_staging_payments.sql`.

Whole-period check: mart cash Jan 2025–Nov 2026 = $281,167.25. Lifetime
cash in `dim_customers` = $281,454.64. Difference $287.39 = 12 successful
payments dated Dec 2026 (recovered retries landing after the mart window).

## 2. One churned-then-reactivated customer — cust_00125

- Spell 1 `sub_cust_00125_1`: started 2025-01-17. Cancel requested
  **2026-03-06**, paid through **2026-03-31** (end of paid period), so
  churn month = **2026-04** (first month not active at month-end).
  `fct_churn` row: voluntary, plan Plus, MRR lost $22.50.
- Spell 2 `sub_cust_00125_2`: started 2026-06-17, same `customer_id`,
  spell_number 2, `is_reactivation = true`, still active.
- `dim_customers`: one row, cohort month 2025-01 (original signup),
  spell_count 2, has_reactivated true, lifetime cash $353.78
  = $276.02 (spell 1, 15 successful payments) + $77.76 (spell 2, 6 payments).
  The customer is never counted as new in June 2026.

## 3. One plan upgrade in the snapshot — sub_cust_00085_1

Annual billing, started 2025-04-14 on Basic. Billing event log
(`raw_plan_changes`): Basic → Plus effective 2025-09-01, Plus → Premium
effective 2026-09-01.

The operational current-state table only ever holds the current plan:

- Load 1 (as of 2026-06-30): Plus, $20.83/mo (= $250 annual / 12),
  updated_at 2025-09-01 → `dbt snapshot` captures it.
- Load 2 overwrites the table (as of 2026-11-30): Premium, $37.50/mo
  (= $450 / 12), updated_at 2026-09-01 → `dbt snapshot` again.

Result in `dim_customer_plan_history` (SCD Type 2):

| plan | monthly price | valid_from | valid_to |
|---|---:|---|---|
| Plus | 20.83 | 2025-09-01 | 2026-09-01 |
| Premium | 37.50 | 2026-09-01 | (current) |

Snapshot totals after the two-load build: 1,138 history rows over 1,084
subscriptions; 989 current rows (= active subscriptions at Nov 2026),
149 closed rows, 54 subscriptions with more than one version.

## 4. Messiness removed in staging (counts)

| table | raw rows | staging rows | removed |
|---|---:|---:|---|
| customers | 1,212 | 1,200 | 12 duplicate rows |
| payments | 8,996 | 8,936 | 60 duplicate payment_ids |
| usage events | 40,680 | 40,617 | 63 invalid dates (dropped, not guessed) |

Status casing/whitespace and three customer date formats are standardised
in staging; no joins happen before staging.
