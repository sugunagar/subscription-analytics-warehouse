# How to explain this project (interview guide)

**60-second version:** "Most of my portfolio is dashboards, so I wanted to
show the layer underneath. I built a subscription analytics warehouse with
SQL and dbt on DuckDB. Raw customers, subscriptions, payments, usage, plan
changes and cancellations land untouched, staging cleans and deduplicates,
intermediate models hold the business logic — who was active each month,
when churn happens — and six marts answer finance, customer and product
questions. MRR is contracted recurring price and is kept separate from
cash collected, churn and reactivation rules are written down before the
code, a dbt snapshot keeps plan history as SCD Type 2, and 56 tests plus
GitHub Actions CI run on every push. The data is synthetic and the README
says so plainly."

**Likely questions:**
- *MRR vs revenue?* MRR = plan price of subscriptions active at month-end
  (annual/12). Cash = successful payments minus refunds. My first draft
  labelled cash as MRR; annual plans and retries break that definition.
- *How do you know the numbers are right?* Reconciliation tests tie marts
  back to staging every build; docs/audit.md traces three KPIs to raw rows.
- *Churn definition?* First month not active at month-end. Cancel Jan 15,
  paid through Jan 31, churn month February. Involuntary: 60-day grace,
  recovered inside it means never churned — and there is a test for that.
- *Snapshot vs event log?* The plan-change event log already has history
  and feeds MRR. The snapshot watches the current-state table that
  overwrites itself; I load it twice with changing data so the SCD2
  history is real, and document that process.
- *Reactivation?* Same customer_id, new subscription and spell number,
  original cohort, LTV across spells. Never a new customer.
- *What would change on Snowflake?* Mostly the connection/profile; models
  use portable SQL. Seeds, tests, snapshot and CI stay the same.
