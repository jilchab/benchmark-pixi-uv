#!/usr/bin/env bash
# Non-time metrics: on-disk environment size, number of locked packages, and
# lockfile size for each variant. Useful context alongside the speed numbers
# (e.g. conda environments are usually larger than PyPI venvs). Writes a
# Markdown table to results/metrics.md.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_tools

out="${RESULTS_DIR}/metrics.md"
{
  echo "| variant | env size | locked packages | lockfile | lockfile size |"
  echo "|---------|---------|-----------------|----------|---------------|"
} > "$out"

for name in "${VARIANT_NAMES[@]}"; do
  echo "ensuring installed: $name"
  ensure_installed "$name" >/dev/null

  tool="$(variant_tool "$name")"
  path="$(variant_path "$name")"
  envp="${path}/$(env_subdir "$name")"

  env_size="$( [[ -d "$envp" ]] && du -sh "$envp" 2>/dev/null | cut -f1 || echo n/a )"

  if [[ "$tool" == "uv" ]]; then
    lockfile="uv.lock"
    pkgs="$(grep -c '^\[\[package\]\]' "${path}/uv.lock" 2>/dev/null || echo n/a)"
  else
    lockfile="pixi.lock"
    pkgs="$(grep -cE '^[[:space:]]*- (conda|pypi):' "${path}/pixi.lock" 2>/dev/null || echo n/a)"
  fi
  lock_size="$(du -sh "${path}/${lockfile}" 2>/dev/null | cut -f1 || echo n/a)"

  echo "| $name | $env_size | $pkgs | $lockfile | $lock_size |" >> "$out"
done

echo
echo "=== metrics ==="
cat "$out"
echo "exported: results/metrics.md"
