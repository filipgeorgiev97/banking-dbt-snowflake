"""
Generate a synthetic retail-banking dataset as CSV files.

The generator simulates a source system that is extracted once a day:

  --day 1   first extract: customers, accounts, merchants and transactions
            from 2025-01-01 to 2025-10-31
  --day 2   next extract: the same data plus
              * ~5% of customers changed (moved city / new risk tier),
                with a newer updated_at  -> exercises the SCD2 snapshot
              * November transactions     -> exercises the incremental model

A small number of suspicious transactions are planted so the fraud rules
in the marts have something to find.

Usage:
    python data/generate_data.py --day 1
    python data/generate_data.py --day 2
"""
import argparse
import csv
import random
from datetime import datetime, timedelta
from pathlib import Path

CITIES = [("Sofia", "BG"), ("Plovdiv", "BG"), ("Varna", "BG"), ("Berlin", "DE"), ("Munich", "DE"),
          ("Vienna", "AT"), ("Madrid", "ES"), ("Milan", "IT"), ("Paris", "FR"), ("Amsterdam", "NL")]
FIRST = ["Ivan", "Maria", "Georgi", "Elena", "Dimitar", "Anna", "Nikolay", "Sofia", "Lukas", "Emma",
         "Marco", "Giulia", "Pablo", "Lucia", "Hugo", "Chloe", "Daan", "Sanne", "Felix", "Mia"]
LAST = ["Petrov", "Ivanova", "Dimitrov", "Georgieva", "Muller", "Schmidt", "Rossi", "Garcia",
        "Bauer", "Dubois", "de Vries", "Stoyanov", "Hristova", "Moreau", "Fischer", "Romano"]
MERCHANT_CATEGORIES = {
    "Groceries": (5, 120), "Restaurants": (8, 90), "Fuel": (30, 110), "Online Shopping": (10, 400),
    "Travel": (60, 1500), "Utilities": (40, 250), "Entertainment": (8, 80), "Electronics": (40, 2000),
}
# how often each category is used for an everyday card payment
CATEGORY_WEIGHTS = {"Groceries": 35, "Restaurants": 20, "Fuel": 12, "Online Shopping": 12,
                    "Entertainment": 10, "Utilities": 6, "Travel": 3, "Electronics": 2}
CURRENCY_BY_COUNTRY = {"BG": "EUR", "DE": "EUR", "AT": "EUR", "ES": "EUR", "IT": "EUR",
                       "FR": "EUR", "NL": "EUR", "US": "USD", "GB": "GBP"}

DAY1_END = datetime(2025, 10, 31, 23, 59)
DAY2_END = datetime(2025, 11, 30, 23, 59)
START = datetime(2025, 1, 1)


def write_csv(path, header, rows):
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)


def generate_transactions(rng, accounts, merchants, start, end, first_id):
    """Yield transaction rows for every account between start and end."""
    txns, tid = [], first_id
    merchants_by_cat = {}
    for m in merchants:
        merchants_by_cat.setdefault(m[2], []).append(m)
    for acc in accounts:
        acc_id, cust_id, acc_type, opened = acc[0], acc[1], acc[2], datetime.fromisoformat(acc[3])
        home_country = acc[6]
        # monthly salary into current accounts
        month = max(start, opened).replace(day=1)
        while month <= end:
            if acc_type == "current":
                ts = month.replace(day=25, hour=9)
                if start <= ts <= end and ts >= opened:
                    txns.append([tid, acc_id, ts.isoformat(sep=" "), "salary", None,
                                 round(rng.uniform(1500, 5500), 2), "EUR", home_country, "transfer"])
                    tid += 1
            month = (month + timedelta(days=32)).replace(day=1)
        if acc_type != "current":
            # savings accounts: occasional transfers in
            for _ in range(rng.randint(2, 8)):
                ts = start + timedelta(seconds=rng.randint(0, int((end - start).total_seconds())))
                if ts >= opened:
                    txns.append([tid, acc_id, ts.isoformat(sep=" "), "transfer_in", None,
                                 round(rng.uniform(100, 2000), 2), "EUR", home_country, "transfer"])
                    tid += 1
            continue
        # card payments, ATM withdrawals and fees
        days = (end - max(start, opened)).days
        for _ in range(int(days * rng.uniform(0.2, 0.9))):
            ts = max(start, opened) + timedelta(seconds=rng.randint(0, max(1, int(days * 86400))))
            r = rng.random()
            if r < 0.85:
                cat = rng.choices(list(CATEGORY_WEIGHTS), weights=list(CATEGORY_WEIGHTS.values()))[0]
                m = rng.choice(merchants_by_cat[cat])
                lo, hi = MERCHANT_CATEGORIES[m[2]]
                country = m[3]
                txns.append([tid, acc_id, ts.isoformat(sep=" "), "card_payment", m[0],
                             round(rng.uniform(lo, hi), 2), CURRENCY_BY_COUNTRY[country], country,
                             rng.choice(["chip", "contactless", "online"])])
            elif r < 0.97:
                txns.append([tid, acc_id, ts.isoformat(sep=" "), "atm_withdrawal", None,
                             rng.choice([20, 50, 100, 200, 300]), "EUR", home_country, "atm"])
            else:
                txns.append([tid, acc_id, ts.isoformat(sep=" "), "fee", None,
                             rng.choice([1.5, 2.0, 4.99]), "EUR", home_country, "internal"])
            tid += 1
    return txns, tid


def plant_fraud(rng, txns, accounts, merchants, start, end, first_id):
    """Add a few suspicious patterns: card-testing bursts and unusually large foreign payments."""
    tid = first_id
    current = [a for a in accounts if a[2] == "current"]
    foreign = [m for m in merchants if m[3] in ("US", "GB")]
    for acc in rng.sample(current, k=max(3, len(current) // 80)):
        base = start + timedelta(seconds=rng.randint(0, int((end - start).total_seconds()) - 3600))
        # burst of small online payments within minutes ("card testing")
        for i in range(rng.randint(4, 7)):
            m = rng.choice(foreign)
            txns.append([tid, acc[0], (base + timedelta(minutes=2 * i)).isoformat(sep=" "), "card_payment",
                         m[0], round(rng.uniform(1, 9), 2), CURRENCY_BY_COUNTRY[m[3]], m[3], "online"])
            tid += 1
        # followed by a very large payment
        m = rng.choice(foreign)
        txns.append([tid, acc[0], (base + timedelta(minutes=30)).isoformat(sep=" "), "card_payment",
                     m[0], round(rng.uniform(2500, 6000), 2), CURRENCY_BY_COUNTRY[m[3]], m[3], "online"])
        tid += 1
    return tid


def main(day: int, out_dir: Path, seed: int, n_customers: int):
    rng = random.Random(seed)
    out_dir.mkdir(parents=True, exist_ok=True)

    # ---- customers ------------------------------------------------------
    customers = []
    for cid in range(1, n_customers + 1):
        city, country = rng.choice(CITIES)
        created = START - timedelta(days=rng.randint(30, 2000))
        customers.append([cid, rng.choice(FIRST), rng.choice(LAST), f"customer{cid}@example.com",
                          city, country, rng.choices(["low", "medium", "high"], [80, 17, 3])[0],
                          created.date().isoformat(), created.isoformat(sep=" ")])

    # ---- accounts -------------------------------------------------------
    accounts, aid = [], 1
    for c in customers:
        for acc_type in ["current"] + (["savings"] if rng.random() < 0.45 else []):
            opened = START + timedelta(days=rng.randint(-400, 200))
            accounts.append([aid, c[0], acc_type, opened.isoformat(sep=" "),
                             round(rng.uniform(0, 3000) if acc_type == "current" else rng.uniform(500, 20000), 2),
                             "EUR", c[5]])
            aid += 1

    # ---- merchants ------------------------------------------------------
    merchants = []
    for mid in range(1, 301):
        cat = rng.choice(list(MERCHANT_CATEGORIES))
        country = rng.choices(["BG", "DE", "AT", "ES", "IT", "FR", "NL", "US", "GB"],
                              [30, 15, 8, 8, 8, 8, 8, 8, 7])[0]
        merchants.append([mid, f"{cat} Merchant {mid:03d}", cat, country])

    # ---- transactions: day 1 history ------------------------------------
    txns, next_id = generate_transactions(rng, accounts, merchants, START, DAY1_END, 1)
    next_id = plant_fraud(rng, txns, accounts, merchants, START, DAY1_END, next_id)

    if day >= 2:
        # customer changes -> new version of the row with a newer updated_at
        for c in rng.sample(customers, k=max(1, n_customers // 20)):
            city, country = rng.choice(CITIES)
            c[4], c[5] = city, country
            c[6] = rng.choice(["low", "medium", "high"])
            c[8] = (DAY1_END + timedelta(days=rng.randint(1, 25))).isoformat(sep=" ")
        new, next_id = generate_transactions(rng, accounts, merchants,
                                             DAY1_END + timedelta(minutes=1), DAY2_END, next_id)
        txns += new
        plant_fraud(rng, txns, accounts, merchants, DAY1_END + timedelta(minutes=1), DAY2_END, next_id)

    txns.sort(key=lambda t: t[0])
    write_csv(out_dir / "customers.csv", ["customer_id", "first_name", "last_name", "email", "city",
                                          "country_code", "risk_tier", "customer_since", "updated_at"], customers)
    write_csv(out_dir / "accounts.csv", ["account_id", "customer_id", "account_type", "opened_at",
                                         "opening_balance", "currency", "home_country"], accounts)
    write_csv(out_dir / "merchants.csv", ["merchant_id", "merchant_name", "category", "country_code"], merchants)
    write_csv(out_dir / "transactions.csv", ["transaction_id", "account_id", "transaction_ts", "transaction_type",
                                             "merchant_id", "amount", "currency", "country_code", "channel"], txns)
    print(f"Day {day} extract: {len(customers)} customers, {len(accounts)} accounts, "
          f"{len(merchants)} merchants, {len(txns)} transactions -> {out_dir}/")


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--day", type=int, choices=[1, 2], default=1)
    p.add_argument("--out", default=str(Path(__file__).parent / "raw"))
    p.add_argument("--seed", type=int, default=42)
    p.add_argument("--customers", type=int, default=800)
    a = p.parse_args()
    main(a.day, Path(a.out), a.seed, a.customers)
