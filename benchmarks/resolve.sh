#!/usr/bin/env bash
# Resolve / lock: delete the lockfile, then re-solve the dependency graph.
# Measures the solver only (registry metadata stays cached); nothing is
# installed. This is what you pay when adding/updating a dependency.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_tools
run_scenario "resolve" resolve_prepare resolve_cmd --warmup "$WARMUP"
