"""Shared chart styling so every figure in the project looks like it belongs together."""

import matplotlib as mpl
import matplotlib.pyplot as plt

# Categorical colors, used in this fixed order. The order was checked to stay
# distinguishable for common types of color blindness.
SERIES = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac", "#008a17", "#6a4ce2", "#ec4647"]

# Single-hue blue ramp for magnitude (heat maps): light = low, dark = high.
BLUES = ["#cce3fd", "#9dc8f7", "#6aabf1", "#338ced", "#2370cd", "#1757ac", "#0e3d7e"]

INK = "#191919"        # titles, values
INK_2 = "#666666"      # axis labels, ticks, legend, subtitles
GRID = "#e7e7e7"
BASELINE = "#c2c2c2"
NEUTRAL = "#b5b5b5"    # de-emphasised bars


def apply_style() -> None:
    mpl.rcParams.update({
        "font.family": "sans-serif",
        "font.sans-serif": ["Inter", "Segoe UI", "Helvetica Neue", "Arial", "DejaVu Sans"],
        "font.size": 10.5,
        "axes.titlesize": 13,
        "axes.titleweight": "semibold",
        "axes.titlelocation": "left",
        "axes.titlepad": 14,
        "axes.labelsize": 10,
        "axes.labelcolor": INK_2,
        "axes.edgecolor": BASELINE,
        "axes.linewidth": 0.8,
        "axes.spines.top": False,
        "axes.spines.right": False,
        "axes.spines.left": False,
        "axes.grid": True,
        "axes.grid.axis": "y",
        "axes.axisbelow": True,
        "grid.color": GRID,
        "grid.linewidth": 0.8,
        "xtick.color": INK_2,
        "ytick.color": INK_2,
        "xtick.major.size": 0,
        "ytick.major.size": 0,
        "text.color": INK,
        "legend.frameon": False,
        "legend.fontsize": 9.5,
        "legend.labelcolor": INK_2,
        "figure.facecolor": "white",
        "axes.facecolor": "white",
        "savefig.facecolor": "white",
        "savefig.bbox": "tight",
        "savefig.dpi": 160,
        "axes.prop_cycle": mpl.cycler(color=SERIES),
    })


def subtitle(ax, text: str) -> None:
    """Secondary line under the chart title."""
    ax.text(0, 1.02, text, transform=ax.transAxes, color=INK_2, fontsize=9.5, va="bottom")


def finish(fig, path) -> None:
    fig.savefig(path)
    plt.close(fig)
