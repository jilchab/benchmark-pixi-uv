#!/usr/bin/env bash
# CI-style locked install: cache warm, environment removed, install strictly
# from the committed lockfile (fails if the lock is out of date with the
# manifest). This mirrors a reproducible CI job that restored its package cache.
#   uv:   uv sync --locked
#   pixi: pixi install --locked
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_tools
run_scenario "ci-locked" warm_prepare locked_cmd --warmup "$WARMUP"
