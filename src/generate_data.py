"""
Generate the simulated dataset for Lumen Home Goods, a fictional online home-goods store.

Why simulated data?
    Real e-commerce order data with customer IDs is almost never public. Simulating it
    lets the project use a realistic relational schema (customers -> orders -> order
    lines -> products, plus marketing spend) and include the messy parts real
    analysts deal with: test accounts, duplicate event rows, cancellations and returns.

How it works (high level)
    1. Build a product catalog (62 products, 6 categories) with prices and unit costs.
    2. Acquire new customers every month (growing trend + holiday spike), each with an
       acquisition channel and, sometimes, a first-order discount code.
    3. Give every customer a hidden "buying rate" and a monthly chance of churning.
       Both depend on channel, discount and what they bought first. Then simulate
       month by month whether they come back and order again.
    4. Write marketing spend per channel per month.
    5. Inject data-quality problems on purpose (internal test accounts and duplicated
       order lines) so the SQL has something real to catch.

The random seed is fixed, so every run produces identical CSVs.

Usage:
    python src/generate_data.py
"""

from pathlib import Path

import numpy as np
import pandas as pd

SEED = 42
START_MONTH = "2024-01"
END_MONTH = "2025-12"
OUT_DIR = Path(__file__).resolve().parents[1] / "data" / "raw"

rng = np.random.default_rng(SEED)

# --------------------------------------------------------------------------------------
# 1. Product catalog
# --------------------------------------------------------------------------------------
CATALOG = {
    "Kitchen": [
        ("Ceramic Mixing Bowl Set", 48), ("Cast Iron Skillet 10in", 39), ("Bamboo Cutting Board", 26),
        ("Stainless Utensil Set", 34), ("Glass Food Storage Set", 42), ("Stoneware Dinner Plates (4)", 56),
        ("Linen Tea Towels (3)", 22), ("Olive Wood Serving Board", 44), ("Enamel Dutch Oven", 89),
        ("Pour-Over Coffee Kit", 38), ("Silicone Baking Mats (2)", 18), ("Spice Jar Set", 32),
        ("Chef's Knife 8in", 64), ("Glass Carafe", 24),
    ],
    "Bath": [
        ("Turkish Cotton Towel Set", 68), ("Waffle Bath Robe", 72), ("Teak Bath Mat", 49),
        ("Ceramic Soap Dispenser", 19), ("Eucalyptus Shower Steamers", 16), ("Linen Shower Curtain", 54),
        ("Bamboo Bath Caddy", 36), ("Hand Towels (2)", 24), ("Lavender Bath Salts", 14),
        ("Cotton Washcloths (6)", 18),
    ],
    "Bedding": [
        ("Percale Sheet Set Queen", 119), ("Percale Sheet Set King", 139), ("Linen Duvet Cover", 189),
        ("Down-Alternative Comforter", 149), ("Weighted Blanket 15lb", 129), ("Cotton Quilt", 159),
        ("Memory Foam Pillow", 59), ("Pillowcase Pair", 39), ("Wool Throw Blanket", 98),
        ("Mattress Protector", 64),
    ],
    "Decor": [
        ("Ceramic Vase Large", 58), ("Woven Wall Hanging", 74), ("Framed Botanical Print", 64),
        ("Faux Olive Tree 5ft", 149), ("Scented Candle Trio", 36), ("Round Wall Mirror", 129),
        ("Jute Area Rug 5x8", 159), ("Velvet Throw Pillow", 34), ("Brass Picture Frame", 28),
        ("Terracotta Planter Set", 42), ("Decorative Tray", 38), ("Linen Table Runner", 29),
    ],
    "Lighting": [
        ("Rattan Pendant Light", 119), ("Ceramic Table Lamp", 98), ("Arc Floor Lamp", 229),
        ("LED String Lights", 24), ("Brass Wall Sconce", 89), ("Paper Lantern Shade", 32),
        ("Dimmable Desk Lamp", 59), ("Smart Bulb 4-Pack", 45),
    ],
    "Storage": [
        ("Woven Storage Baskets (3)", 54), ("Under-Bed Storage Bins", 39), ("Floating Wall Shelves", 64),
        ("Entryway Shoe Rack", 79), ("Linen Closet Organizers", 46), ("Acrylic Drawer Dividers", 22),
        ("Canvas Laundry Hamper", 34), ("Over-Door Hooks", 18),
    ],
}

# Category behaviour: gross margin range, chance an order is returned, effect on repeat buying.
# Consumable categories (kitchen, bath) pull customers back more often than one-off purchases.
CATEGORY_PROFILE = {
    "Kitchen":  dict(margin=(0.48, 0.60), return_rate=0.03, repeat_mult=1.30, weight=0.24),
    "Bath":     dict(margin=(0.52, 0.66), return_rate=0.03, repeat_mult=1.25, weight=0.17),
    "Bedding":  dict(margin=(0.40, 0.52), return_rate=0.07, repeat_mult=1.00, weight=0.20),
    "Decor":    dict(margin=(0.50, 0.64), return_rate=0.09, repeat_mult=0.85, weight=0.18),
    "Lighting": dict(margin=(0.34, 0.46), return_rate=0.13, repeat_mult=0.80, weight=0.09),
    "Storage":  dict(margin=(0.40, 0.54), return_rate=0.04, repeat_mult=1.00, weight=0.12),
}


def build_products() -> pd.DataFrame:
    rows, pid = [], 1001
    for category, items in CATALOG.items():
        lo, hi = CATEGORY_PROFILE[category]["margin"]
        # Zipf-like popularity inside each category so a few products dominate sales.
        ranks = rng.permutation(len(items)) + 1
        for (name, price), rank in zip(items, ranks):
            price = price - 0.01 if price > 20 else price - 0.05  # $48 -> $47.99
            margin = rng.uniform(lo, hi)
            rows.append(dict(
                product_id=pid, product_name=name, category=category,
                unit_price=round(price, 2), unit_cost=round(price * (1 - margin), 2),
                _popularity=1 / rank ** 1.1,
            ))
            pid += 1
    return pd.DataFrame(rows)


# --------------------------------------------------------------------------------------
# 2. Customers
# --------------------------------------------------------------------------------------
CHANNELS = ["Organic Search", "Paid Search", "Paid Social", "Email/Referral", "Affiliate"]
BASE_MIX = np.array([0.30, 0.22, 0.25, 0.13, 0.10])
HOLIDAY_MIX = np.array([0.24, 0.20, 0.38, 0.10, 0.08])   # Nov/Dec lean on paid social

# Behavioural assumptions per channel.
#   repeat_mult: how often the customer comes back to buy (relative)
#   churn: monthly probability the customer is "gone for good"
#   promo_share: share of first orders that used a discount code
#   cac: average cost to acquire one customer (used for marketing spend)
CHANNEL_PROFILE = {
    "Organic Search": dict(repeat_mult=1.15, churn=0.07, promo_share=0.12, cac=9),
    "Paid Search":    dict(repeat_mult=1.00, churn=0.08, promo_share=0.20, cac=46),
    "Paid Social":    dict(repeat_mult=0.62, churn=0.12, promo_share=0.62, cac=31),
    "Email/Referral": dict(repeat_mult=1.45, churn=0.06, promo_share=0.25, cac=14),
    "Affiliate":      dict(repeat_mult=0.78, churn=0.10, promo_share=0.50, cac=27),
}

ACQ_SEASON = {1: 0.85, 2: 0.90, 3: 1.00, 4: 1.00, 5: 1.05, 6: 1.00,
              7: 0.95, 8: 1.00, 9: 1.00, 10: 1.10, 11: 1.95, 12: 1.50}
BUY_SEASON = {1: 0.85, 2: 0.90, 3: 1.00, 4: 1.00, 5: 1.00, 6: 0.95,
              7: 0.95, 8: 1.00, 9: 1.00, 10: 1.05, 11: 1.60, 12: 1.30}

STATES = ["CA", "TX", "NY", "FL", "IL", "PA", "OH", "GA", "NC", "WA", "MA", "NJ",
          "VA", "AZ", "CO", "MI", "MN", "OR", "TN", "MD"]
STATE_W = np.array([14, 10, 9, 8, 5, 5, 4, 4, 4, 4, 4, 4, 3, 3, 3, 3, 3, 3, 3, 3], float)
STATE_W /= STATE_W.sum()


def random_day(month: pd.Period) -> pd.Timestamp:
    """Random date in the month; November orders cluster around Black Friday week."""
    days = month.days_in_month
    if month.month == 11 and rng.random() < 0.5:
        day = int(rng.integers(24, 31))
    else:
        day = int(rng.integers(1, days + 1))
    return pd.Timestamp(year=month.year, month=month.month, day=day)


def pick_lines(products: pd.DataFrame, by_cat: dict, anchor_category: str | None) -> list[tuple]:
    """Choose the products and quantities for one order."""
    n_lines = rng.choice([1, 2, 3, 4], p=[0.56, 0.28, 0.11, 0.05])
    cats = list(CATEGORY_PROFILE)
    cat_w = np.array([CATEGORY_PROFILE[c]["weight"] for c in cats])
    chosen = {}
    for i in range(n_lines):
        if i == 0 and anchor_category is not None:
            cat = anchor_category
        else:
            cat = rng.choice(cats, p=cat_w)
        pool = by_cat[cat]
        pid = int(rng.choice(pool.index, p=pool["_w"].values))
        if pid in chosen:
            continue
        consumable = cat in ("Kitchen", "Bath")
        qty = int(rng.choice([1, 2, 3], p=[0.70, 0.24, 0.06] if consumable else [0.92, 0.07, 0.01]))
        chosen[pid] = qty
    return list(chosen.items())


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    products = build_products().set_index("product_id")
    by_cat = {}
    for cat, grp in products.groupby("category"):
        g = grp.copy()
        g["_w"] = g["_popularity"] / g["_popularity"].sum()
        by_cat[cat] = g
    product_cat = products["category"].to_dict()
    product_price = products["unit_price"].to_dict()

    months = pd.period_range(START_MONTH, END_MONTH, freq="M")
    trend = np.linspace(205, 385, len(months))

    customers, orders, lines = [], [], []
    spend_rows = []
    cust_id, order_id, line_id = 1, 500001, 1

    def add_order(cid, date, discount, anchor_cat):
        nonlocal order_id, line_id
        picked = pick_lines(products, by_cat, anchor_cat)
        worst_return = max(CATEGORY_PROFILE[product_cat[p]]["return_rate"] for p, _ in picked)
        r = rng.random()
        status = "cancelled" if r < 0.015 else ("returned" if r < 0.015 + worst_return else "completed")
        orders.append(dict(order_id=order_id, customer_id=cid, order_date=date.date().isoformat(),
                           status=status, discount_pct=discount))
        for pid, qty in picked:
            lines.append(dict(line_id=line_id, order_id=order_id, product_id=pid,
                              quantity=qty, unit_price=product_price[pid]))
            line_id += 1
        order_id += 1
        return product_cat[picked[0][0]]

    for m_idx, month in enumerate(months):
        holiday = month.month in (11, 12)
        n_new = rng.poisson(trend[m_idx] * ACQ_SEASON[month.month])
        mix = HOLIDAY_MIX if holiday else BASE_MIX
        new_channels = rng.choice(CHANNELS, size=n_new, p=mix)

        for ch in new_channels:
            prof = CHANNEL_PROFILE[ch]
            first_date = random_day(month)
            promo_p = min(prof["promo_share"] * (1.35 if holiday else 1.0), 0.9)
            first_discount = 0.0
            if rng.random() < promo_p:
                first_discount = 0.25 if holiday else float(rng.choice([0.10, 0.15, 0.20]))

            customers.append(dict(
                customer_id=cust_id,
                email=f"customer{cust_id:05d}@example.com",
                signup_date=first_date.date().isoformat(),
                acquisition_channel=ch,
                state=str(rng.choice(STATES, p=STATE_W)),
            ))
            first_cat = add_order(cust_id, first_date, first_discount, None)

            # Hidden behaviour for this customer.
            rate = (0.135 * prof["repeat_mult"]
                    * (0.72 if first_discount > 0 else 1.0)
                    * CATEGORY_PROFILE[first_cat]["repeat_mult"]
                    * rng.gamma(1.6, 1 / 1.6))
            churn = prof["churn"]

            # Month-by-month repeat purchasing after the first order.
            for later in months[m_idx + 1:]:
                if rng.random() < churn:
                    break
                n_orders = rng.poisson(rate * BUY_SEASON[later.month])
                for _ in range(n_orders):
                    promo = later.month == 11 and rng.random() < 0.40
                    disc = 0.20 if promo else (0.10 if rng.random() < 0.08 else 0.0)
                    anchor = first_cat if rng.random() < 0.35 else None
                    add_order(cust_id, random_day(later), disc, anchor)
            cust_id += 1

        # Marketing spend for the month, per channel.
        counts = pd.Series(new_channels).value_counts()
        for ch in CHANNELS:
            n = int(counts.get(ch, 0))
            cac = CHANNEL_PROFILE[ch]["cac"] * (1.35 if (holiday and ch == "Paid Social") else 1.0)
            spend = n * cac * rng.lognormal(0, 0.10)
            spend_rows.append(dict(month=str(month), channel=ch, spend=round(spend, 2)))

    # ----------------------------------------------------------------------------------
    # 5. Data-quality problems, on purpose
    # ----------------------------------------------------------------------------------
    # (a) Internal QA accounts placing $0 test orders throughout the period.
    for k in range(1, 19):
        first = random_day(months[int(rng.integers(0, 6))])
        customers.append(dict(customer_id=cust_id, email=f"qa+{k}@lumenhome-test.com",
                              signup_date=first.date().isoformat(), acquisition_channel="Internal",
                              state="CA"))
        add_order(cust_id, first, 1.0, None)
        for _ in range(int(rng.integers(2, 7))):
            add_order(cust_id, random_day(months[int(rng.integers(6, len(months)))]), 1.0, None)
        cust_id += 1

    # (b) A checkout bug fired some order lines twice (same order, product, qty, price).
    lines_df = pd.DataFrame(lines)
    dup_orders = rng.choice(lines_df["order_id"].unique(), size=110, replace=False)
    dups = lines_df[lines_df["order_id"].isin(dup_orders)].groupby("order_id").head(1).copy()
    dups["line_id"] = np.arange(line_id, line_id + len(dups))
    lines_df = pd.concat([lines_df, dups]).sort_values(["order_id", "line_id"])

    pd.DataFrame(customers).to_csv(OUT_DIR / "customers.csv", index=False)
    (products.drop(columns="_popularity").reset_index()
     .to_csv(OUT_DIR / "products.csv", index=False))
    pd.DataFrame(orders).sort_values(["order_date", "order_id"]).to_csv(OUT_DIR / "orders.csv", index=False)
    lines_df.to_csv(OUT_DIR / "order_items.csv", index=False)
    pd.DataFrame(spend_rows).to_csv(OUT_DIR / "marketing_spend.csv", index=False)

    print(f"customers:   {len(customers):,}")
    print(f"orders:      {len(orders):,}")
    print(f"order lines: {len(lines_df):,}")
    print(f"products:    {len(products):,}")
    print(f"wrote CSVs to {OUT_DIR}")


if __name__ == "__main__":
    main()
