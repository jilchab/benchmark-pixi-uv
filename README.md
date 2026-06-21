# uv vs pixi — packaging speed benchmark

A small, reproducible benchmark that compares [uv](https://docs.astral.sh/uv/)
and [pixi](https://pixi.sh/) on the everyday operations of a Python project:
installing, locking, restoring from a lockfile, and running a script.

It uses [hyperfine](https://github.com/sharkdp/hyperfine) to time each operation
and produces a single Markdown report with one chart per scenario.

## What is being compared

Three project variants share the **same code** ([main.py](uv-project/main.py),
a numpy + pandas workload) and the **same Python version (3.13)** so the only
thing that differs is the package manager and where packages come from:

| Variant      | Tool   | Package source        | Project dir                |
|--------------|--------|-----------------------|----------------------------|
| `uv`         | uv     | PyPI (wheels)         | [uv-project/](uv-project/) |
| `pixi-pypi`  | pixi   | PyPI (via pixi)       | [pixi-pypi/](pixi-pypi/)   |
| `pixi-conda` | pixi   | conda-forge           | [pixi-conda/](pixi-conda/) |

`pixi-pypi` and `pixi-conda` isolate two separate questions: *pixi vs uv on the
same (PyPI) packages*, and *the cost of the conda-forge ecosystem*.

## Scenarios

Each scenario resets state with hyperfine's `--prepare` step before every timed
run, so the numbers reflect the real cost of the operation.

| Scenario       | What it measures                                                         | Command timed                          |
|----------------|--------------------------------------------------------------------------|----------------------------------------|
| `cold-install` | Empty cache + no env (+ no interpreter): full resolve + download + install | `uv sync` / `pixi install`             |
| `warm-install` | Cache kept, env removed: rebuild env from already-downloaded packages     | `uv sync` / `pixi install`             |
| `ci-locked`    | Env removed, install strictly from the committed lockfile                 | `uv sync --locked` / `pixi install --locked` |
| `noop`         | Env already up to date: pure "nothing to do" overhead                     | `uv sync` / `pixi install`             |
| `resolve`      | Lockfile deleted, re-solve the dependency graph (metadata cached)         | `uv lock` / `pixi lock`                |
| `run-script`   | Launch overhead + the numpy/pandas workload                               | `uv run --no-sync python main.py` / `pixi run python main.py` |
| `metrics`      | Non-time context: on-disk env size, locked package count, lockfile size   | (no timing)                            |

> **Note on `cold-install`:** because the prepare step clears the cache and
> drops the interpreter, the *first* timed run is naturally slower than the
> rest (OS filesystem cache, warm TLS connections). That is expected — do **not**
> add `--warmup`, since warming up would repopulate the cache and defeat a
> *cold* benchmark. Prefer `RUNS=1` for the most honest "fresh CI runner" number.

## Requirements

Install the three CLI tools (the scripts check for them and fail early if any
are missing):

```bash
brew install uv pixi hyperfine
```

To regenerate the aggregated report you also need `python3` (standard library
only — no extra packages).

## Usage

Run everything (all scenarios + metrics, then build the report):

```bash
benchmarks/run-all.sh
```

Run a subset of scenarios:

```bash
benchmarks/run-all.sh warm-install resolve
```

Run a single scenario directly:

```bash
bash benchmarks/warm-install.sh
```

Regenerate the Markdown report from existing JSON results without re-timing:

```bash
python3 benchmarks/report.py
```

## Tuning (environment variables)

All knobs are read by [benchmarks/lib.sh](benchmarks/lib.sh):

| Variable              | Default            | Effect                                                        |
|-----------------------|--------------------|---------------------------------------------------------------|
| `RUNS`                | `5` (`3` for cold) | Timed runs per command.                                        |
| `WARMUP`              | `1`                | Warmup runs before timing (not used by `cold-install`).       |
| `PY_VERSION`          | `3.13`             | Python version every variant targets.                         |
| `INCLUDE_INTERPRETER` | `1`                | If `1`, cold start also re-provisions the Python interpreter. |
| `VARIANTS`            | all three          | Space-separated subset, e.g. `VARIANTS="uv pixi-pypi"`.        |

Examples:

```bash
# More samples per command
RUNS=10 benchmarks/run-all.sh

# Only the uv variant, single cold run
VARIANTS=uv RUNS=1 bash benchmarks/cold-install.sh

# Skip re-provisioning the interpreter on cold start
INCLUDE_INTERPRETER=0 benchmarks/run-all.sh cold-install
```

## Output

Everything lands in [results/](results/) (gitignored):

- `results/<scenario>.json` — raw hyperfine export (source of truth).
- `results/<scenario>.md` — hyperfine's own Markdown table per scenario.
- `results/metrics.md` — env size / package count / lockfile size table.
- `results/report.md` — **the aggregated report**: one table + one Mermaid bar
  chart per scenario, with metrics appended. Built by
  [benchmarks/report.py](benchmarks/report.py).

Charts use a linear scale so large gaps (e.g. uv being ~35× faster on
`warm-install`) stay visually obvious; exact values are always in the table
above each chart. Mermaid charts render on GitHub and in editors with an
up-to-date Mermaid version.

## How it works

- [benchmarks/lib.sh](benchmarks/lib.sh) — shared config + helpers: variant
  lookup, the per-tool primitive commands, the per-scenario `--prepare` steps,
  and a generic `run_scenario()` that drives hyperfine and exports JSON + MD.
- One small script per scenario (e.g.
  [benchmarks/warm-install.sh](benchmarks/warm-install.sh)) that just calls
  `run_scenario` with the right prepare + command functions.
- [benchmarks/run-all.sh](benchmarks/run-all.sh) — orchestrator.
- [benchmarks/report.py](benchmarks/report.py) — reads the JSON exports and
  writes `results/report.md`.

## Fairness notes

- uv is forced to use a **managed** CPython (`UV_PYTHON_PREFERENCE=only-managed`)
  so it provisions its own interpreter, like pixi does — no unfair reuse of a
  system Python.
- All variants pin Python `3.13` and the same numpy/pandas floors.
- `pixi-pypi` and `uv` resolve the **identical** PyPI packages, isolating the
  tool from the package source.
- conda-forge sometimes lags PyPI on the very newest releases, so `pixi-conda`
  may resolve a slightly older numpy than the PyPI variants — a real property of
  the conda ecosystem, not a benchmarking artifact.
