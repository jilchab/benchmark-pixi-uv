#!/usr/bin/env bash
# Cold install: empty cache + no environment (+ no interpreter by default).
# Measures the worst case: full resolve + download + install from scratch.
# This is the closest analogue to a brand-new CI runner with no caches.
#
# Network-bound and the slowest scenario, so it defaults to fewer runs.
: "${RUNS:=3}"
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_tools
# No --warmup: a warmup run would populate the cache and defeat "cold".
run_scenario "cold-install" cold_prepare install_cmd
