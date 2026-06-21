#!/usr/bin/env bash
# Warm install: cache stays populated, only the environment is removed.
# Measures how fast each tool can rebuild a virtual environment from already
# downloaded packages -- the common "I deleted my venv" / cached-CI case.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_tools
run_scenario "warm-install" warm_prepare install_cmd --warmup "$WARMUP"
