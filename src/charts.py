"""Charts for the README, drawn from the SQL query results."""

from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
from matplotlib.colors import LinearSegmentedColormap
from matplotlib.ticker import FuncFormatter

from plot_style import BLUES, INK, INK_2, SERIES, apply_style, finish, subtitle

ROOT = Path(__file__).resolve().parents[1]
IMG = ROOT / "images"

usd_k = FuncFormatter(lambda v, _: f"${v / 1000:,.0f}k")


def monthly_revenue_chart(df: pd.DataFrame) -> None:
    df = df.copy()
    df["returning_customer_revenue"] = df["returning_customer_revenue"].fillna(0)
    labels = pd.to_datetime(df["order_month"]).dt.strftime("%b\n%Y")
    labels = [lab if i % 3 == 0 else lab.split("\n")[0] for i, lab in enumerate(labels)]
    x = np.arange(len(df))

    fig, ax = plt.subplots(figsize=(10, 4.6))
    ax.bar(x, df["new_customer_revenue"], width=0.72, color=SERIES[0], label="New customers",
           edgecolor="white", linewidth=1.2)
    ax.bar(x, df["returning_customer_revenue"], width=0.72, bottom=df["new_customer_revenue"],
           color=SERIES[1], label="Returning customers", edgecolor="white", linewidth=1.2)
    ax.set_xticks(x, labels, fontsize=8.5)
    ax.yaxis.set_major_formatter(usd_k)
    ax.set_xlim(-0.6, len(df) - 0.4)
    ax.set_title("Returning customers grew from 9% to over half of monthly revenue", pad=26)
    subtitle(ax, "Net revenue by month, split by whether the order was the customer's first")
    ax.legend(loc="upper left", ncols=2, bbox_to_anchor=(0, 1.0))
    finish(fig, IMG / "monthly_revenue.png")


def cohort_heatmap(df: pd.DataFrame, max_months: int = 12) -> None:
    grid = (df[df["months_since_first"].between(1, max_months)]
            .pivot(index="cohort_month", columns="months_since_first", values="retention_pct"))
    cmap = LinearSegmentedColormap.from_list("blues", BLUES)
    vmax = np.nanpercentile(grid.values, 98)

    fig, ax = plt.subplots(figsize=(9.5, 8.2))
    ax.grid(False)
    im = ax.imshow(grid.values, cmap=cmap, vmin=0, vmax=vmax, aspect="auto")
    # Light 1px surface gaps between cells.
    ax.set_xticks(np.arange(-0.5, grid.shape[1], 1), minor=True)
    ax.set_yticks(np.arange(-0.5, grid.shape[0], 1), minor=True)
    ax.grid(which="minor", color="white", linewidth=1.5)
    ax.tick_params(which="minor", length=0)

    for i in range(grid.shape[0]):
        for j in range(grid.shape[1]):
            v = grid.values[i, j]
            if np.isnan(v):
                continue
            ax.text(j, i, f"{v:.0f}", ha="center", va="center", fontsize=7.5,
                    color="white" if v > vmax * 0.55 else INK)

    ax.set_xticks(range(grid.shape[1]), grid.columns)
    ax.set_yticks(range(grid.shape[0]), pd.to_datetime(grid.index).strftime("%b %Y"), fontsize=8.5)
    ax.set_xlabel("Months since first order")
    ax.xaxis.set_label_position("top")
    ax.xaxis.tick_top()
    ax.set_title("About 1 in 10 customers buys again the month after their first order;\nby month 12 it's closer to 1 in 20", pad=64)
    ax.text(0, 1.088, "% of each first-order cohort that ordered in month N  ·  "
            "blank cells = not enough time has passed yet",
            transform=ax.transAxes, color=INK_2, fontsize=9.5)
    cbar = fig.colorbar(im, ax=ax, fraction=0.03, pad=0.02)
    cbar.outline.set_visible(False)
    cbar.ax.tick_params(colors=INK_2, labelsize=8.5)
    cbar.set_label("% of cohort", color=INK_2)
    finish(fig, IMG / "cohort_retention_heatmap.png")


def channel_economics_chart(df: pd.DataFrame) -> None:
    df = df.sort_values("ltv_to_cac")
    y = np.arange(len(df))
    h = 0.36

    fig, ax = plt.subplots(figsize=(9.5, 4.6))
    ax.grid(axis="y", visible=False)
    ax.grid(axis="x", visible=True)
    ax.barh(y + h / 2 + 0.02, df["ltv_12m_gross_profit"], height=h, color=SERIES[0],
            label="12-month gross profit per customer (LTV)")
    ax.barh(y - h / 2 - 0.02, df["cac"], height=h, color=SERIES[1],
            label="Cost to acquire a customer (CAC)")
    for yi, (ltv, ratio) in enumerate(zip(df["ltv_12m_gross_profit"], df["ltv_to_cac"])):
        ax.text(ltv + 2, yi + h / 2 + 0.02, f"{ratio:.1f}x LTV:CAC", va="center", fontsize=9,
                color=INK, fontweight="semibold" if ratio < 3 else "normal")
    ax.set_yticks(y, df["channel"])
    ax.xaxis.set_major_formatter(FuncFormatter(lambda v, _: f"${v:,.0f}"))
    ax.set_xlim(0, df["ltv_12m_gross_profit"].max() * 1.32)
    ax.set_title("Every paid channel falls short of 3x LTV:CAC; organic and referral clear it easily", pad=26)
    subtitle(ax, "Customers acquired in 2024, first 365 days. Rule of thumb: LTV:CAC of 3x or more is healthy")
    ax.legend(loc="lower right", ncols=1)
    finish(fig, IMG / "channel_ltv_vs_cac.png")


def rfm_chart(df: pd.DataFrame) -> None:
    order = ["Champions", "Loyal", "Promising", "New", "At Risk", "Lapsing", "One-and-Done"]
    df = df.set_index("segment").loc[order].iloc[::-1]
    y = np.arange(len(df))
    h = 0.36

    fig, ax = plt.subplots(figsize=(9.5, 4.8))
    ax.grid(axis="y", visible=False)
    ax.grid(axis="x", visible=True)
    ax.barh(y + h / 2 + 0.02, df["pct_customers"], height=h, color=SERIES[0], label="% of customers")
    ax.barh(y - h / 2 - 0.02, df["pct_revenue"], height=h, color=SERIES[1], label="% of revenue")
    for yi, (c, r) in enumerate(zip(df["pct_customers"], df["pct_revenue"])):
        ax.text(c + 0.5, yi + h / 2 + 0.02, f"{c:.0f}%", va="center", fontsize=8.5, color=INK_2)
        ax.text(r + 0.5, yi - h / 2 - 0.02, f"{r:.0f}%", va="center", fontsize=8.5, color=INK_2)
    ax.set_yticks(y, df.index)
    ax.xaxis.set_major_formatter(FuncFormatter(lambda v, _: f"{v:.0f}%"))
    ax.set_title("6% of customers (Champions) bring in 21% of revenue", pad=26)
    subtitle(ax, "RFM segments as of Dec 31, 2025: share of customers vs share of lifetime revenue")
    ax.legend(loc="upper right")
    finish(fig, IMG / "rfm_segments.png")


def make_all_charts(results: dict[str, pd.DataFrame]) -> None:
    apply_style()
    IMG.mkdir(exist_ok=True)
    monthly_revenue_chart(results["monthly_revenue"])
    cohort_heatmap(results["cohort_retention"])
    channel_economics_chart(results["channel_unit_economics"])
    rfm_chart(results["rfm_segment_summary"])
    print(f"charts saved to {IMG.relative_to(ROOT)}/")
