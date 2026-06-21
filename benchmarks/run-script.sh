#!/usr/bin/env bash
# Run: execute main.py through each tool's runner on an already-installed env.
# Measures launcher overhead + the actual workload (numpy/pandas in main.py).
# Note: pixi-conda uses conda-forge numpy (different BLAS build) so its compute
# time can legitimately differ from the PyPI variants -- that is a real finding.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_tools

for name in "${VARIANT_NAMES[@]}"; do
  echo "ensuring installed: $name"
  ensure_installed "$name" >/dev/null
done

run_scenario "run-script" none run_cmd --warmup "$WARMUP"
