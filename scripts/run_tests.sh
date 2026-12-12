#!/usr/bin/env bash
# Usage: scripts/run_tests.sh [filter] | --selftest-fail
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
ARGS=()
if [ "${1:-}" = "--selftest-fail" ]; then
  ARGS+=("--dir=res://tests/fixtures/selftest_fail" "--timeout=2")
elif [ -n "${1:-}" ]; then
  ARGS+=("--filter=$1")
fi
STATUS=0
# Refresh the global class cache (new class_name scripts) before running.
timeout 300 "$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true
timeout "${TEST_TIMEOUT:-1800}" "$GODOT" --headless --path "$ROOT" res://tests/run_tests.tscn -- "${ARGS[@]}" || STATUS=$?
if [ "${1:-}" != "--selftest-fail" ] && [ -z "${1:-}" ] && command -v python3 >/dev/null && [ -d "$ROOT/tools/tests" ]; then
  echo "[py] tools unittests"
  (cd "$ROOT" && python3 -I -m unittest discover -s tools/tests -t . 2>&1) || STATUS=1
fi
exit $STATUS
