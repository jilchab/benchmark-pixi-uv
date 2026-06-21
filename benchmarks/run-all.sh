#!/usr/bin/env bash
# Orchestrator: runs the full benchmark suite and drops all results in results/.
#
# Usage:
#   benchmarks/run-all.sh                 # everything
#   RUNS=10 benchmarks/run-all.sh         # more samples per command
#   benchmarks/run-all.sh warm-install resolve   # only selected scenarios
#
# Scenarios (also runnable individually): cold-install, warm-install, noop,
# resolve, run-script, ci-locked, metrics.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${HERE}/lib.sh"
require_tools

ALL=(metrics cold-install warm-install noop resolve run-script ci-locked)
SCENARIOS=("$@")
[[ ${#SCENARIOS[@]} -gt 0 ]] || SCENARIOS=("${ALL[@]}")

echo "config: RUNS=${RUNS} WARMUP=${WARMUP} PY_VERSION=${PY_VERSION} INCLUDE_INTERPRETER=${INCLUDE_INTERPRETER}"
echo "variants: ${VARIANT_NAMES[*]}"
echo "results -> ${RESULTS_DIR}"

for s in "${SCENARIOS[@]}"; do
  script="${HERE}/${s}.sh"
  if [[ -x "$script" ]]; then
    bash "$script"
  else
    echo "skipping unknown scenario: $s" >&2
  fi
done

# Aggregate everything into a single Markdown report with Mermaid charts.
python3 "${HERE}/report.py" || echo "report generation skipped (python3 not found)" >&2

echo
echo "=== done. results in results/ ==="
ls -1 "${RESULTS_DIR}"
