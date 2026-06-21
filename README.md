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

## Results

Macbook Pro M1 Pro 32GB Tahoe 26.5.1
`RUNS=10 benchmarks/run-all.sh`

### cold-install

Empty cache and no environment (interpreter re-provisioned): full resolve + download + install. Worst case / fresh CI runner.

| Variant | Mean [s] | Min [s] | Max [s] | Relative |
|---|---:|---:|---:|---:|
| uv | 2.347 ± 0.324 | 2.023 | 2.904 | 1.00× |
| pixi-pypi | 15.948 ± 0.319 | 15.186 | 16.324 | 6.79× |
| pixi-conda | 13.968 ± 0.485 | 13.159 | 14.823 | 5.95× |

```mermaid
%%{init: {'theme':'base','themeVariables':{'xyChart':{'plotColorPalette':'#2E9E5B, #3B82F6, #E8833A'}}}}%%
xychart-beta
    title "cold-install — mean time (s, lower is better)"
    x-axis ["uv", "pixi-pypi", "pixi-conda"]
    y-axis "Time (s)"
    bar [2.347, 0, 0]
    bar [0, 15.948, 0]
    bar [0, 0, 13.968]
```

### warm-install

Cache kept, environment removed: rebuild the environment from already-downloaded packages.

| Variant | Mean [s] | Min [s] | Max [s] | Relative |
|---|---:|---:|---:|---:|
| uv | 0.106 ± 0.025 | 0.081 | 0.148 | 1.00× |
| pixi-pypi | 2.958 ± 0.466 | 1.845 | 3.561 | 28.03× |
| pixi-conda | 0.842 ± 0.400 | 0.524 | 1.500 | 7.98× |

```mermaid
%%{init: {'theme':'base','themeVariables':{'xyChart':{'plotColorPalette':'#2E9E5B, #3B82F6, #E8833A'}}}}%%
xychart-beta
    title "warm-install — mean time (s, lower is better)"
    x-axis ["uv", "pixi-pypi", "pixi-conda"]
    y-axis "Time (s)"
    bar [0.106, 0, 0]
    bar [0, 2.958, 0]
    bar [0, 0, 0.842]
```

### ci-locked

Environment removed, install strictly from the committed lockfile (`--locked`). Reproducible CI with a restored cache.

| Variant | Mean [s] | Min [s] | Max [s] | Relative |
|---|---:|---:|---:|---:|
| uv | 0.096 ± 0.014 | 0.083 | 0.130 | 1.00× |
| pixi-pypi | 2.615 ± 1.041 | 1.752 | 4.626 | 27.15× |
| pixi-conda | 0.937 ± 0.434 | 0.522 | 1.554 | 9.73× |

```mermaid
%%{init: {'theme':'base','themeVariables':{'xyChart':{'plotColorPalette':'#2E9E5B, #3B82F6, #E8833A'}}}}%%
xychart-beta
    title "ci-locked — mean time (s, lower is better)"
    x-axis ["uv", "pixi-pypi", "pixi-conda"]
    y-axis "Time (s)"
    bar [0.096, 0, 0]
    bar [0, 2.615, 0]
    bar [0, 0, 0.937]
```

### noop

Environment already up to date: pure overhead of deciding there is nothing to do.

| Variant | Mean [ms] | Min [ms] | Max [ms] | Relative |
|---|---:|---:|---:|---:|
| uv | 26.6 ± 11.2 | 18.5 | 50.0 | 1.32× |
| pixi-pypi | 23.2 ± 6.5 | 18.3 | 36.8 | 1.15× |
| pixi-conda | 20.1 ± 7.3 | 17.0 | 40.5 | 1.00× |

```mermaid
%%{init: {'theme':'base','themeVariables':{'xyChart':{'plotColorPalette':'#2E9E5B, #3B82F6, #E8833A'}}}}%%
xychart-beta
    title "noop — mean time (ms, lower is better)"
    x-axis ["uv", "pixi-pypi", "pixi-conda"]
    y-axis "Time (ms)"
    bar [26.6, 0, 0]
    bar [0, 23.2, 0]
    bar [0, 0, 20.1]
```

### resolve

Delete the lockfile and re-solve the dependency graph from scratch (metadata cached).

| Variant | Mean [ms] | Min [ms] | Max [ms] | Relative |
|---|---:|---:|---:|---:|
| uv | 26.7 ± 2.2 | 24.1 | 31.3 | 1.00× |
| pixi-pypi | 276.7 ± 65.6 | 195.4 | 395.4 | 10.36× |
| pixi-conda | 177.4 ± 47.7 | 131.9 | 251.4 | 6.65× |

```mermaid
%%{init: {'theme':'base','themeVariables':{'xyChart':{'plotColorPalette':'#2E9E5B, #3B82F6, #E8833A'}}}}%%
xychart-beta
    title "resolve — mean time (ms, lower is better)"
    x-axis ["uv", "pixi-pypi", "pixi-conda"]
    y-axis "Time (ms)"
    bar [26.7, 0, 0]
    bar [0, 276.7, 0]
    bar [0, 0, 177.4]
```

### run-script

Execute `main.py` through each tool's runner: launch overhead + the numpy/pandas workload.

| Variant | Mean [s] | Min [s] | Max [s] | Relative |
|---|---:|---:|---:|---:|
| uv | 0.777 ± 0.067 | 0.694 | 0.886 | 1.00× |
| pixi-pypi | 1.156 ± 0.056 | 1.075 | 1.249 | 1.49× |
| pixi-conda | 1.192 ± 0.203 | 1.021 | 1.465 | 1.53× |

```mermaid
%%{init: {'theme':'base','themeVariables':{'xyChart':{'plotColorPalette':'#2E9E5B, #3B82F6, #E8833A'}}}}%%
xychart-beta
    title "run-script — mean time (s, lower is better)"
    x-axis ["uv", "pixi-pypi", "pixi-conda"]
    y-axis "Time (s)"
    bar [0.777, 0, 0]
    bar [0, 1.156, 0]
    bar [0, 0, 1.192]
```

### Environment metrics

| variant | env size | locked packages | lockfile | lockfile size |
|---------|---------|-----------------|----------|---------------|
| uv |  62M | 6 | uv.lock |  24K |
| pixi-pypi | 231M | 40 | pixi.lock |  16K |
| pixi-conda | 276M | 60 | pixi.lock |  20K |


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
