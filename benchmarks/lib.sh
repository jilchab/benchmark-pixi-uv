#!/usr/bin/env bash
# Shared configuration and helpers for the uv-vs-pixi benchmark harness.
#
# Sourced by every scenario script. Defines:
#   - the three benchmark variants (uv / pixi-pypi / pixi-conda)
#   - per-tool primitive commands (install, resolve, run, locked install)
#   - per-scenario "prepare" steps that reset state before each timed run
#   - a generic run_scenario() helper that drives hyperfine
#
# Tunable via environment variables:
#   RUNS                 number of timed runs per command            (default 5)
#   WARMUP               warmup runs before timing                   (default 1)
#   PY_VERSION           Python version all variants target          (default 3.13)
#   INCLUDE_INTERPRETER  1 = cold start also re-provisions Python    (default 1)

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RESULTS_DIR="${ROOT_DIR}/results"
mkdir -p "$RESULTS_DIR"

RUNS="${RUNS:-5}"
WARMUP="${WARMUP:-1}"
PY_VERSION="${PY_VERSION:-3.13}"
INCLUDE_INTERPRETER="${INCLUDE_INTERPRETER:-1}"

# Force uv to always use a *managed* CPython (never the system one), so it is
# comparable to pixi, which always provisions its own interpreter.
UV_ENV="UV_PYTHON_PREFERENCE=only-managed"

# The variants we benchmark, in display order. Override with e.g.
#   VARIANTS="uv pixi-pypi" benchmarks/warm-install.sh
if [[ -n "${VARIANTS:-}" ]]; then
  read -r -a VARIANT_NAMES <<< "$VARIANTS"
else
  VARIANT_NAMES=(uv pixi-pypi pixi-conda)
fi

# --- variant lookup -------------------------------------------------------

variant_dir() {
  case "$1" in
    uv)         echo "uv-project" ;;
    pixi-pypi)  echo "pixi-pypi" ;;
    pixi-conda) echo "pixi-conda" ;;
    *) echo "unknown variant: $1" >&2; return 1 ;;
  esac
}

variant_tool() {
  case "$1" in
    uv)     echo "uv" ;;
    pixi-*) echo "pixi" ;;
    *) echo "unknown variant: $1" >&2; return 1 ;;
  esac
}

# Absolute path to a variant's project directory.
variant_path() { echo "${ROOT_DIR}/$(variant_dir "$1")"; }

# Relative path (inside the project dir) of the installed environment.
env_subdir() {
  case "$(variant_tool "$1")" in
    uv)   echo ".venv" ;;
    pixi) echo ".pixi/envs/default" ;;
  esac
}

# --- preconditions --------------------------------------------------------

require_tools() {
  local missing=0 t
  for t in uv pixi hyperfine; do
    if ! command -v "$t" >/dev/null 2>&1; then
      echo "ERROR: required tool '$t' not found in PATH" >&2
      missing=1
    fi
  done
  [[ "$missing" -eq 0 ]] || exit 1
}

# Make sure a variant is fully installed (used as an out-of-band setup step
# before scenarios that measure an already-installed environment).
ensure_installed() {
  local name tool path
  name="$1"; tool="$(variant_tool "$name")"; path="$(variant_path "$name")"
  case "$tool" in
    uv)   ( cd "$path" && env $UV_ENV uv sync ) ;;
    pixi) ( cd "$path" && pixi install ) ;;
  esac
}

# --- timed commands (the thing being measured) ----------------------------

install_cmd() {
  local name tool path
  name="$1"; tool="$(variant_tool "$name")"; path="$(variant_path "$name")"
  case "$tool" in
    uv)   echo "cd '$path' && env $UV_ENV uv sync" ;;
    pixi) echo "cd '$path' && pixi install" ;;
  esac
}

resolve_cmd() {
  local name tool path
  name="$1"; tool="$(variant_tool "$name")"; path="$(variant_path "$name")"
  case "$tool" in
    uv)   echo "cd '$path' && env $UV_ENV uv lock" ;;
    pixi) echo "cd '$path' && pixi lock" ;;
  esac
}

run_cmd() {
  local name tool path
  name="$1"; tool="$(variant_tool "$name")"; path="$(variant_path "$name")"
  # --no-sync / pre-installed env: measure launch overhead + the script itself,
  # not a dependency sync.
  case "$tool" in
    uv)   echo "cd '$path' && env $UV_ENV uv run --no-sync python main.py" ;;
    pixi) echo "cd '$path' && pixi run python main.py" ;;
  esac
}

locked_cmd() {
  local name tool path
  name="$1"; tool="$(variant_tool "$name")"; path="$(variant_path "$name")"
  case "$tool" in
    uv)   echo "cd '$path' && env $UV_ENV uv sync --locked" ;;
    pixi) echo "cd '$path' && pixi install --locked" ;;
  esac
}

# --- prepare steps (reset state before each timed run) --------------------

# Cold: empty the download cache AND remove the environment. With
# INCLUDE_INTERPRETER=1 we also drop the Python interpreter so it is
# re-provisioned (fairest cold start). Trailing '|| true' keeps hyperfine
# from aborting if e.g. the interpreter was already absent.
cold_prepare() {
  local name tool path p
  name="$1"; tool="$(variant_tool "$name")"; path="$(variant_path "$name")"
  case "$tool" in
    uv)
      p="cd '$path' && env $UV_ENV uv cache clean && rm -rf .venv"
      if [[ "$INCLUDE_INTERPRETER" == "1" ]]; then
        p="$p && uv python uninstall ${PY_VERSION}"
      fi
      echo "$p || true" ;;
    pixi)
      # pixi keeps Python in its package cache, so clearing the cache already
      # forces the interpreter to be re-downloaded on the next install.
      echo "cd '$path' && pixi clean cache -y && rm -rf .pixi/envs || true" ;;
  esac
}

# Warm: keep the populated cache, remove only the environment.
warm_prepare() {
  local name tool path
  name="$1"; tool="$(variant_tool "$name")"; path="$(variant_path "$name")"
  case "$tool" in
    uv)   echo "cd '$path' && rm -rf .venv" ;;
    pixi) echo "cd '$path' && rm -rf .pixi/envs" ;;
  esac
}

# Resolve: delete the lockfile so the solver runs from scratch (cache kept).
resolve_prepare() {
  local name tool path
  name="$1"; tool="$(variant_tool "$name")"; path="$(variant_path "$name")"
  case "$tool" in
    uv)   echo "cd '$path' && rm -f uv.lock" ;;
    pixi) echo "cd '$path' && rm -f pixi.lock" ;;
  esac
}

# --- generic hyperfine driver --------------------------------------------

# Usage: run_scenario <scenario-name> <prepare-fn|none> <command-fn> [extra hyperfine args...]
# Builds one hyperfine invocation comparing all variants side by side and
# exports JSON + Markdown into results/.
run_scenario() {
  local scenario="$1" prepare_fn="$2" command_fn="$3"; shift 3
  local args=(--runs "$RUNS" "$@")
  local name
  for name in "${VARIANT_NAMES[@]}"; do
    if [[ "$prepare_fn" != "none" ]]; then
      args+=(--prepare "$("$prepare_fn" "$name")")
    fi
    args+=(--command-name "$name" "$("$command_fn" "$name")")
  done
  args+=(--export-json "${RESULTS_DIR}/${scenario}.json")
  args+=(--export-markdown "${RESULTS_DIR}/${scenario}.md")

  echo
  echo "=== scenario: ${scenario} (runs=${RUNS}) ==="
  hyperfine "${args[@]}"
  echo "exported: results/${scenario}.json, results/${scenario}.md"
}
