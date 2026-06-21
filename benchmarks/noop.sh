#!/usr/bin/env bash
# No-op install: environment already up to date with the lockfile.
# Measures pure overhead -- how long the tool takes to decide "nothing to do".
# This is what you pay on every CI run / every `run` when nothing changed.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_tools

# Make sure every variant is fully installed before timing (out of band).
for name in "${VARIANT_NAMES[@]}"; do
  echo "ensuring installed: $name"
  ensure_installed "$name" >/dev/null
done

# No prepare: each timed run re-checks an already-synced environment.
run_scenario "noop" none install_cmd --warmup "$WARMUP"
