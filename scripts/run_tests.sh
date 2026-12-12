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
OUT="$(mktemp)"
timeout "${TEST_TIMEOUT:-1800}" "$GODOT" --headless --path "$ROOT" --fixed-fps 60 res://tests/run_tests.tscn -- "${ARGS[@]}" 2>&1 | tee "$OUT"
STATUS=${PIPESTATUS[0]}
if [ "${1:-}" = "--selftest-fail" ]; then
  # Expected outcome: every fixture FAILs, none pass, exit 1. Anything else = broken runner (exit 2).
  ok=1
  for f in "$ROOT"/tests/fixtures/selftest_fail/test_*.gd "$ROOT"/tests/fixtures/selftest_fail/test_*.gd.txt; do
    name="$(basename "$f" .txt)"
    grep -q "^FAIL .*${name}" "$OUT" || { echo "SELFTEST BROKEN: $name did not FAIL"; ok=0; }
  done
  grep -q "^SUMMARY passed=0 " "$OUT" || { echo "SELFTEST BROKEN: some fixture passed"; ok=0; }
  [ "$STATUS" -eq 1 ] || { echo "SELFTEST BROKEN: exit $STATUS"; ok=0; }
  rm -f "$OUT"
  if [ $ok -eq 1 ]; then echo "SELFTEST OK (all fixtures failed as expected)"; exit 1; fi
  exit 2
fi
rm -f "$OUT"
if [ "${1:-}" != "--selftest-fail" ] && [ -z "${1:-}" ] && command -v python3 >/dev/null && [ -d "$ROOT/tools/tests" ]; then
  echo "[py] tools unittests"
  (cd "$ROOT" && python3 -I -m unittest discover -s tools/tests 2>&1) || STATUS=1
fi
exit $STATUS
