#!/usr/bin/env bash
# The whole suite in independent parts at once (same tests as scripts/run_tests.sh, ~3x faster on 4 CPUs).
# Usage: scripts/run_tests_parallel.sh [jobs, default 3]. Each part has its own user-data folder.
# tests/net opens sockets and is timing-sensitive, so it runs alone after the rest.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; JOBS="${1:-3}"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
OUT="$(mktemp -d)"; TPL="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates"
timeout 300 "$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true
part() { # name, runner args
  local n="$1"; shift; mkdir -p "$OUT/$n/godot"; [ -d "$TPL" ] && ln -sfn "$TPL" "$OUT/$n/godot/export_templates"
  XDG_DATA_HOME="$OUT/$n" timeout 1500 "$GODOT" --headless --path "$ROOT" --fixed-fps 60 res://tests/run_tests.tscn -- "$@" >"$OUT/$n.log" 2>&1
  grep -q '^SUMMARY' "$OUT/$n.log" || echo "FAIL $n: runner did not finish" >>"$OUT/$n.log"; }
export -f part; export OUT TPL GODOT ROOT
{ for d in unit redline; do echo "$d --dir=res://tests/$d"; done
  # integration, split by the first letter after test_
  for f in "$ROOT"/tests/integration/test_*.gd; do b="$(basename "$f")"; echo "${b:5:1}"; done | sort -u |
    while read -r c; do echo "int_$c --dir=res://tests/integration --filter=/test_$c"; done
} | xargs -P "$JOBS" -L1 bash -c 'part "$@"' _
part net --dir=res://tests/net
grep -h '^FAIL' "$OUT"/*.log
P=$(cat "$OUT"/*.log | sed -n 's/^SUMMARY passed=\([0-9]*\).*/\1/p' | awk '{s+=$1} END {print s+0}'); F=$(grep -h '^FAIL' "$OUT"/*.log | wc -l)
echo "TOTAL passed=$P failed=$F (logs: $OUT)"
(cd "$ROOT" && python3 -I -m unittest discover -s tools/tests 2>&1 | tail -1)
[ "$F" -eq 0 ]
