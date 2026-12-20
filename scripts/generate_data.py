"""Generate synthetic subscription-company raw data.

Synthetic only. Deterministic (seed 42). Deliberately messy in the ways real
source systems are messy: duplicate rows, mixed date formats, inconsistent
status casing, failed payments, refunds, and a few invalid usage dates.

Outputs CSVs to data/raw/ plus two current-state loads to data/state_loads/.
The current-state table is the operational system of record that OVERWRITES
each customer's current plan; dbt snapshot is run against load 1, then the
table is overwritten with load 2 and snapshot runs again, producing real
SCD Type 2 history. Plan changes are also kept as an event log
(raw_plan_changes) because billing/MRR history needs effective dates.
"""
import csv
import os
import random
from calendar import monthrange
from datetime import date, timedelta

random.seed(42)

ROOT = os.path.join(os.path.dirname(__file__), "..")
RAW = os.path.join(ROOT, "data", "raw")
LOADS = os.path.join(ROOT, "data", "state_loads")
os.makedirs(RAW, exist_ok=True)
os.makedirs(LOADS, exist_ok=True)

START = date(2025, 1, 1)
END = date(2026, 11, 30)  # last complete month
LOAD1_DATE = date(2026, 6, 30)
LOAD2_DATE = date(2026, 11, 30)

PLANS = {"Basic": 12.0, "Plus": 25.0, "Premium": 45.0}
PLAN_ORDER = ["Basic", "Plus", "Premium"]
CHURN_HAZARD = {"Basic": 0.045, "Plus": 0.030, "Premium": 0.020}
REGIONS = ["North America", "Europe", "Asia Pacific", "Latin America"]
CHANNELS = ["Organic", "Paid Search", "Referral", "Partner", "Social"]
TAX_RATE = 0.08
N_CUSTOMERS = 1200


def month_end(d):
    return date(d.year, d.month, monthrange(d.year, d.month)[1])


def add_months(d, n):
    y = d.year + (d.month - 1 + n) // 12
    m = (d.month - 1 + n) % 12 + 1
    return date(y, m, min(d.day, monthrange(y, m)[1]))


def fmt_messy(d, styles=("%Y-%m-%d", "%m/%d/%Y", "%d-%b-%Y")):
    return d.strftime(random.choice(styles))


def messy_status(s):
    return random.choice([s, s.lower(), s.upper(), f" {s} "])


def monthly_recurring(plan, billing, discount_pct):
    base = PLANS[plan] if billing == "monthly" else PLANS[plan] * 10 / 12
    return round(base * (1 - discount_pct / 100), 2)


customers, subscriptions, payments, usage, plan_changes, cancellations = [], [], [], [], [], []
pay_seq = 0
event_seq = 0


def add_payment(sub, paid_at, amount, status):
    global pay_seq
    pay_seq += 1
    payments.append({
        "payment_id": f"pay_{pay_seq:07d}",
        "subscription_id": sub["subscription_id"],
        "customer_id": sub["customer_id"],
        "paid_at": paid_at.strftime("%Y-%m-%d") if random.random() < 0.85 else paid_at.strftime("%m/%d/%Y"),
        "amount_usd": f"{amount:.2f}",
        "payment_status": messy_status(status),
        "payment_method": random.choice(["card", "card", "card", "paypal", "bank_debit"]),
    })


def simulate_spell(customer_id, spell_no, start):
    """Simulate one subscription spell. Returns the subscription dict."""
    plan = random.choices(PLAN_ORDER, weights=[45, 35, 20])[0]
    billing = "annual" if random.random() < 0.25 else "monthly"
    discount = random.choice([0, 0, 0, 0, 10, 20])
    sub = {
        "subscription_id": f"sub_{customer_id}_{spell_no}",
        "customer_id": customer_id,
        "plan_name": plan,
        "billing_period": billing,
        "start_date": start,
        "cancel_requested_date": None,
        "paid_through_date": None,   # end of last paid period
        "grace_end_date": None,      # involuntary only: failure + 60 days
        "end_reason": None,          # voluntary / involuntary / None (active)
        "recurring_discount_pct": discount,
        "_plan_timeline": [(start, plan)],  # (effective_date, plan)
        "_recovered_months": [],            # months with a recovered failure
        "_failure_date": None,
    }
    current_plan = plan
    month_cursor = date(start.year, start.month, 1)
    months_alive = 0
    while month_cursor <= END:
        months_alive += 1
        # plan change effective first of next month
        if months_alive > 2 and random.random() < 0.015:
            idx = PLAN_ORDER.index(current_plan)
            step = 1 if idx == 0 else (-1 if idx == 2 else random.choice([-1, 1]))
            new_plan = PLAN_ORDER[idx + step]
            eff = add_months(month_cursor, 1)
            if eff <= END:
                plan_changes.append({
                    "subscription_id": sub["subscription_id"],
                    "customer_id": customer_id,
                    "effective_date": eff.isoformat(),
                    "old_plan_name": current_plan,
                    "new_plan_name": new_plan,
                })
                current_plan = new_plan
                sub["_plan_timeline"].append((eff, new_plan))
        # churn decision (not in first two months)
        if months_alive > 2 and random.random() < CHURN_HAZARD[current_plan]:
            if random.random() < 0.75:
                # voluntary: cancel requested mid-month, paid through month-end
                cancel_day = date(month_cursor.year, month_cursor.month,
                                  random.randint(3, 25))
                if cancel_day < start:
                    cancel_day = start
                sub["cancel_requested_date"] = cancel_day
                sub["paid_through_date"] = month_end(month_cursor)
                sub["end_reason"] = "voluntary"
                cancellations.append({
                    "subscription_id": sub["subscription_id"],
                    "customer_id": customer_id,
                    "cancel_requested_date": cancel_day.isoformat(),
                    "paid_through_date": sub["paid_through_date"].isoformat(),
                    "cancellation_reason": random.choice(
                        ["too expensive", "not using it", "switched provider", "missing features"]),
                })
            else:
                # involuntary: renewal payment fails, 60-day grace, never recovers
                fail_day = date(month_cursor.year, month_cursor.month,
                                min(start.day, 28))
                if fail_day <= start:
                    fail_day = add_months(fail_day, 1)
                sub["_failure_date"] = fail_day
                sub["paid_through_date"] = fail_day - timedelta(days=1)
                sub["grace_end_date"] = fail_day + timedelta(days=60)
                sub["end_reason"] = "involuntary"
            break
        # recovered payment failure (monthly billing only, not in first month)
        if billing == "monthly" and months_alive > 1 and random.random() < 0.02:
            sub["_recovered_months"].append(month_cursor)
        month_cursor = add_months(month_cursor, 1)
    return sub


def plan_as_of(sub, d):
    plan = sub["_plan_timeline"][0][1]
    for eff, p in sub["_plan_timeline"]:
        if eff <= d:
            plan = p
    return plan


def effective_end(sub):
    """Last date the subscription counts as active (for month-end activity)."""
    if sub["end_reason"] == "voluntary":
        return sub["paid_through_date"]
    if sub["end_reason"] == "involuntary":
        return sub["grace_end_date"]  # in dunning grace until this date
    return None


def generate_payments(sub):
    start = sub["start_date"]
    paid_through = sub["paid_through_date"] or END
    if sub["billing_period"] == "annual":
        due = start
        while due <= min(paid_through, END):
            plan = plan_as_of(sub, due)
            amount = PLANS[plan] * 10 * (1 - sub["recurring_discount_pct"] / 100)
            add_payment(sub, due, amount * (1 + TAX_RATE), "successful")
            due = add_months(due, 12)
        if sub["end_reason"] == "involuntary" and sub["_failure_date"]:
            plan = plan_as_of(sub, sub["_failure_date"])
            amount = PLANS[plan] * 10 * (1 - sub["recurring_discount_pct"] / 100)
            add_payment(sub, sub["_failure_date"], amount * (1 + TAX_RATE), "failed")
            add_payment(sub, sub["_failure_date"] + timedelta(days=14),
                        amount * (1 + TAX_RATE), "failed")
        return
    # monthly billing
    due = start
    while due <= min(paid_through, END):
        plan = plan_as_of(sub, due)
        amount = PLANS[plan] * (1 - sub["recurring_discount_pct"] / 100) * (1 + TAX_RATE)
        due_month = date(due.year, due.month, 1)
        if due_month in sub["_recovered_months"]:
            # failure, then success inside the 60-day grace window
            add_payment(sub, due, amount, "failed")
            add_payment(sub, due + timedelta(days=random.randint(5, 45)),
                        amount, "successful")
        else:
            add_payment(sub, due, amount, "successful")
            if random.random() < 0.01:  # partial refund a few days later
                add_payment(sub, due + timedelta(days=random.randint(2, 10)),
                            amount * 0.5, "refunded")
        due = add_months(due, 1)
    if sub["end_reason"] == "involuntary" and sub["_failure_date"]:
        plan = plan_as_of(sub, sub["_failure_date"])
        amount = PLANS[plan] * (1 - sub["recurring_discount_pct"] / 100) * (1 + TAX_RATE)
        add_payment(sub, sub["_failure_date"], amount, "failed")
        add_payment(sub, sub["_failure_date"] + timedelta(days=14), amount, "failed")
        add_payment(sub, sub["_failure_date"] + timedelta(days=30), amount, "failed")


def generate_usage(sub):
    global event_seq
    start = sub["start_date"]
    end = effective_end(sub) or END
    cursor = date(start.year, start.month, 1)
    base = {"Basic": 6, "Plus": 14, "Premium": 30}
    while cursor <= min(end, END):
        plan = plan_as_of(sub, cursor)
        for _ in range(random.randint(2, 6)):
            event_seq += 1
            day = date(cursor.year, cursor.month, random.randint(1, 28))
            if day < start or day > END:
                continue
            bad = random.random() < 0.002
            usage.append({
                "event_id": f"evt_{event_seq:08d}",
                "customer_id": sub["customer_id"],
                "subscription_id": sub["subscription_id"],
                "event_date": "2026-13-40" if bad else day.isoformat(),
                "event_type": random.choice(["login", "feature_use", "report_run", "export", "api_call"]),
                "usage_units": max(1, int(random.gauss(base[plan] / 4, 3))),
            })
        cursor = add_months(cursor, 1)


# ---- customers and spells -------------------------------------------------
signup_months = []
m = date(2025, 1, 1)
while m <= date(2026, 11, 1):
    signup_months.append(m)
    m = add_months(m, 1)
weights = [1 + i * 0.06 for i in range(len(signup_months))]  # gentle growth

all_subs = []
for i in range(1, N_CUSTOMERS + 1):
    cid = f"cust_{i:05d}"
    sm = random.choices(signup_months, weights=weights)[0]
    signup = date(sm.year, sm.month, random.randint(1, 28))
    customers.append({
        "customer_id": cid,
        "signup_date": fmt_messy(signup),
        "region": random.choices(REGIONS, weights=[50, 25, 15, 10])[0],
        "acquisition_channel": random.choice(CHANNELS),
        "_signup": signup,
    })
    sub = simulate_spell(cid, 1, signup)
    all_subs.append(sub)
    # reactivation: some churned customers return 2-6 months later
    end = effective_end(sub)
    if end and end < date(2026, 6, 1) and random.random() < 0.18:
        restart = add_months(month_end(end), random.randint(2, 6)) + timedelta(days=random.randint(1, 20))
        if restart <= date(2026, 9, 30):
            all_subs.append(simulate_spell(cid, 2, restart))

for sub in all_subs:
    generate_payments(sub)
    generate_usage(sub)
    subscriptions.append({
        "subscription_id": sub["subscription_id"],
        "customer_id": sub["customer_id"],
        "plan_name": sub["plan_name"],
        "billing_period": sub["billing_period"],
        "start_date": sub["start_date"].isoformat(),
        "cancel_requested_date": sub["cancel_requested_date"].isoformat() if sub["cancel_requested_date"] else "",
        "paid_through_date": sub["paid_through_date"].isoformat() if sub["paid_through_date"] else "",
        "grace_end_date": sub["grace_end_date"].isoformat() if sub["grace_end_date"] else "",
        "end_reason": sub["end_reason"] or "",
        "subscription_status": messy_status(
            "active" if not sub["end_reason"] else
            ("cancelled" if sub["end_reason"] == "voluntary" else "past_due")),
        "recurring_discount_pct": sub["recurring_discount_pct"],
    })

# ---- messiness: duplicate rows --------------------------------------------
customers_out = [{k: v for k, v in c.items() if not k.startswith("_")} for c in customers]
customers_out += [dict(c) for c in random.sample(customers_out, 12)]       # dup customers
payments_out = payments + [dict(p) for p in random.sample(payments, 60)]   # dup payments
random.shuffle(customers_out)
random.shuffle(payments_out)
random.shuffle(usage)


def write_csv(path, rows, fields):
    with open(path, "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        for r in rows:
            w.writerow({k: r.get(k, "") for k in fields})
    print(f"{path}: {len(rows)} rows")


write_csv(os.path.join(RAW, "raw_customers.csv"), customers_out,
          ["customer_id", "signup_date", "region", "acquisition_channel"])
write_csv(os.path.join(RAW, "raw_subscriptions.csv"), subscriptions,
          ["subscription_id", "customer_id", "plan_name", "billing_period", "start_date",
           "cancel_requested_date", "paid_through_date", "grace_end_date", "end_reason",
           "subscription_status", "recurring_discount_pct"])
write_csv(os.path.join(RAW, "raw_payments.csv"), payments_out,
          ["payment_id", "subscription_id", "customer_id", "paid_at", "amount_usd",
           "payment_status", "payment_method"])
write_csv(os.path.join(RAW, "raw_usage_events.csv"), usage,
          ["event_id", "customer_id", "subscription_id", "event_date", "event_type", "usage_units"])
write_csv(os.path.join(RAW, "raw_plan_changes.csv"), plan_changes,
          ["subscription_id", "customer_id", "effective_date", "old_plan_name", "new_plan_name"])
write_csv(os.path.join(RAW, "raw_cancellations.csv"), cancellations,
          ["subscription_id", "customer_id", "cancel_requested_date", "paid_through_date",
           "cancellation_reason"])

# ---- current-state loads (the table dbt snapshot watches) ------------------
def state_rows(as_of):
    rows = []
    for sub in all_subs:
        end = effective_end(sub)
        if sub["start_date"] > as_of or (end and end < as_of):
            continue
        plan = plan_as_of(sub, as_of)
        # updated_at = when this row last changed in the operational system
        last_change = sub["start_date"]
        for eff, _ in sub["_plan_timeline"]:
            if eff <= as_of:
                last_change = max(last_change, eff)
        status = "active"
        if sub["end_reason"] == "involuntary" and sub["_failure_date"] and sub["_failure_date"] <= as_of:
            status = "past_due"
            last_change = max(last_change, sub["_failure_date"])
        rows.append({
            "subscription_id": sub["subscription_id"],
            "customer_id": sub["customer_id"],
            "plan_name": plan,
            "billing_period": sub["billing_period"],
            "monthly_recurring_price_usd": monthly_recurring(plan, sub["billing_period"],
                                                             sub["recurring_discount_pct"]),
            "subscription_status": status,
            "updated_at": last_change.isoformat(),
        })
    return rows

fields = ["subscription_id", "customer_id", "plan_name", "billing_period",
          "monthly_recurring_price_usd", "subscription_status", "updated_at"]
write_csv(os.path.join(LOADS, "current_subscription_state_load1.csv"), state_rows(LOAD1_DATE), fields)
write_csv(os.path.join(LOADS, "current_subscription_state_load2.csv"), state_rows(LOAD2_DATE), fields)
print("done")
