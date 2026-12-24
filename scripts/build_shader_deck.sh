#!/usr/bin/env bash
# Rebuilds data/shader_deck.tres, the list of shaders a phone compiles once after an update (src/gfx/shader_prep.gd).
# The test robot plays the whole game without a picture, on every graphics preset, and writes down every shader it
# meets. Run it after adding or changing materials (tests/unit/test_shader_prep.gd says when), then
# scripts/check_shaders.sh, which proves it in a real renderer.
# Usage: scripts/build_shader_deck.sh [folder for the notes]    (minutes; don't edit src/ meanwhile)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
OUT="${1:-$(mktemp -d)}"; mkdir -p "$OUT"
tour() {  # tour <set> <preset> [robot options…]
  local n="${*// /_}"; n="${n//[^A-Za-z0-9_]/}"
  XDG_DATA_HOME="$OUT/user_$n" timeout 1800 "$GODOT" --headless --path "$ROOT" --fixed-fps 60 res://tools/robot/robot.tscn -- \
    --autodrive --set="$1" --preset="$2" --deck="$OUT/$n.txt" "${@:3}" > "$OUT/$n.log" 2>&1 || true
  grep -aqE "SCRIPT ERROR" "$OUT/$n.log" && { echo "tour $n had script errors: $OUT/$n.log"; return 1; }
  echo "$n: $(grep -a "SOAK DONE" "$OUT/$n.log")" | grep "SOAK DONE" || { echo "tour $n did not finish: $OUT/$n.log"; return 1; }
}
export -f tour; export ROOT GODOT OUT
{
  for preset in LOW MEDIUM HIGH ULTRA "RTX UNLOCKED" CINEMATIC; do
    echo "riot '$preset' --stay=40"
    echo "redline '$preset' --stay=40 --only=storm"
  done
  for preset in LOW HIGH "RTX UNLOCKED"; do
    echo "pages '$preset' --stay=3"
    echo "circuits '$preset' --stay=8"
    echo "arcade '$preset' --stay=20 --only=rain"
    echo "free '$preset' --stay=10 --rings=2"
  done
  echo "redline MEDIUM --stay=5 --whole"
  echo "arcade MEDIUM --stay=5 --whole"
  echo "cups MEDIUM --stay=5 --whole"
  echo "cups HIGH --stay=20 --only=storm"
  echo "circuits MEDIUM --stay=100 --to=2 --times=2"  # the second time against a ghost
} | xargs -d '\n' -P"$(nproc)" -I{} bash -c 'tour {}'
"$GODOT" --headless --path "$ROOT" --script res://tools/gfx/build_deck.gd -- "$OUT"/*.txt | grep -aE "^DECK|^never met|ERROR|WARNING"
