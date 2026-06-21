#!/usr/bin/env python3
"""Aggregate hyperfine JSON exports into a single Markdown report.

Reads every ``results/<scenario>.json`` produced by the benchmark scripts and
writes ``results/report.md`` containing, for each scenario:

* a short description,
* a results table (mean +/- stddev, min, max, relative), and
* a Mermaid ``xychart-beta`` bar chart of the mean timings.

Run it after any benchmark run::

    python3 benchmarks/report.py
"""

from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path

RESULTS_DIR = Path(__file__).resolve().parent.parent / "results"
REPORT_PATH = RESULTS_DIR / "report.md"

# Consistent, accessible color per variant (kept identical across every chart so
# a tool is recognisable at a glance). Fallback for any unknown command.
VARIANT_COLORS: dict[str, str] = {
    "uv": "#2E9E5B",          # green
    "pixi-pypi": "#3B82F6",   # blue
    "pixi-conda": "#E8833A",  # orange
}
DEFAULT_COLOR = "#6B7280"  # gray

# Scenario order + human descriptions. Only those with a JSON file are emitted.
SCENARIOS: list[tuple[str, str]] = [
    ("cold-install", "Empty cache and no environment (interpreter re-provisioned): full resolve + download + install. Worst case / fresh CI runner."),
    ("warm-install", "Cache kept, environment removed: rebuild the environment from already-downloaded packages."),
    ("ci-locked", "Environment removed, install strictly from the committed lockfile (`--locked`). Reproducible CI with a restored cache."),
    ("noop", "Environment already up to date: pure overhead of deciding there is nothing to do."),
    ("resolve", "Delete the lockfile and re-solve the dependency graph from scratch (metadata cached)."),
    ("run-script", "Execute `main.py` through each tool's runner: launch overhead + the numpy/pandas workload."),
]


@dataclass(frozen=True)
class Measurement:
    command: str
    mean: float  # seconds
    stddev: float
    min: float
    max: float


def load(scenario: str) -> list[Measurement] | None:
    path = RESULTS_DIR / f"{scenario}.json"
    if not path.exists():
        return None
    data = json.loads(path.read_text())
    return [
        Measurement(
            command=r["command"],
            mean=r["mean"],
            stddev=r.get("stddev") or 0.0,
            min=r["min"],
            max=r["max"],
        )
        for r in data["results"]
    ]


def pick_unit(measurements: list[Measurement]) -> tuple[str, float]:
    """Choose s or ms based on the largest mean, return (label, multiplier)."""
    if max(m.mean for m in measurements) >= 1.0:
        return "s", 1.0
    return "ms", 1000.0


def fmt(value: float, unit: str) -> str:
    return f"{value:.3f}" if unit == "s" else f"{value:.1f}"


def render_scenario(title: str, desc: str, measurements: list[Measurement]) -> str:
    unit, mult = pick_unit(measurements)
    baseline = min(m.mean for m in measurements)

    lines = [f"## {title}", "", desc, ""]

    # Results table.
    lines += [
        f"| Variant | Mean [{unit}] | Min [{unit}] | Max [{unit}] | Relative |",
        "|---|---:|---:|---:|---:|",
    ]
    for m in measurements:
        rel = m.mean / baseline if baseline else 1.0
        mean_s = f"{fmt(m.mean * mult, unit)} ± {fmt(m.stddev * mult, unit)}"
        lines.append(
            f"| {m.command} | {mean_s} | {fmt(m.min * mult, unit)} | "
            f"{fmt(m.max * mult, unit)} | {rel:.2f}× |"
        )
    lines.append("")

    lines += render_chart(title, measurements, unit, mult)
    return "\n".join(lines)


def render_chart(
    title: str, measurements: list[Measurement], unit: str, mult: float
) -> list[str]:
    """Mermaid xychart-beta bar chart on a linear scale.

    One bar series per variant (others zero) so each variant gets its own color
    from ``plotColorPalette`` -- xychart colors by series, not by individual bar.
    A linear scale keeps large speed gaps (e.g. 35x) visually obvious.
    """
    n = len(measurements)
    labels = ", ".join(f'"{m.command}"' for m in measurements)
    palette = ", ".join(VARIANT_COLORS.get(m.command, DEFAULT_COLOR) for m in measurements)

    series: list[str] = []
    for i, m in enumerate(measurements):
        row = ["0"] * n
        row[i] = fmt(m.mean * mult, unit)
        series.append(f"    bar [{', '.join(row)}]")

    return [
        "```mermaid",
        "%%{init: {'theme':'base','themeVariables':{'xyChart':{'plotColorPalette':'"
        + palette
        + "'}}}}%%",
        "xychart-beta",
        f'    title "{title} — mean time ({unit}, lower is better)"',
        f"    x-axis [{labels}]",
        f'    y-axis "Time ({unit})"',
        *series,
        "```",
        "",
    ]


def main() -> None:
    sections = [
        "# uv vs pixi — benchmark report",
        "",
        "Generated from hyperfine JSON exports in `results/`. "
        "Lower is better in every chart. Variants: `uv` (PyPI), "
        "`pixi-pypi` (PyPI via pixi), `pixi-conda` (conda-forge).",
        "",
    ]

    found = False
    for scenario, desc in SCENARIOS:
        measurements = load(scenario)
        if not measurements:
            continue
        found = True
        sections.append(render_scenario(scenario, desc, measurements))

    metrics = RESULTS_DIR / "metrics.md"
    if metrics.exists():
        sections += ["## Environment metrics", "", metrics.read_text().strip(), ""]

    if not found:
        sections.append("_No benchmark results found. Run `benchmarks/run-all.sh` first._")

    REPORT_PATH.write_text("\n".join(sections).rstrip() + "\n")
    print(f"wrote {REPORT_PATH.relative_to(RESULTS_DIR.parent)}")


if __name__ == "__main__":
    main()
