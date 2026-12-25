#!/usr/bin/env bash
# Proves that data/shader_deck.tres is complete: a first start gets the graphics ready (src/gfx/shader_prep.gd), then
# the test robot plays on, and nothing new may be compiled any more. The first start must also never stand still, not
# even on few worker threads (WORKERS=2 is fewer than any phone has). What is compiled all the same is named with the
# line of script that asked for it.
# Usage: [WORKERS=2] [PRESET=HIGH] scripts/check_shaders.sh [set or set:from-to …]
# RIOT goes in two parts: a software renderer keeps a GB for every map or two, and all fourteen don't fit in 16 GB.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
WORK="$(mktemp -d)"
HOME_DIR="$WORK/godot/app_userdata/Torque Riot"
START_LIMIT=300; ROBOT_LIMIT=2400
[ $# -gt 0 ] || set -- pages riot:0-4 riot:4-7 riot:7-10 riot:10-12 riot:12-14 redline
if [ -n "${WORKERS:-}" ]; then
  [ ! -e "$ROOT/override.cfg" ] || { echo "override.cfg exists: move it away first"; exit 1; }
  trap 'rm -f "$ROOT/override.cfg"' EXIT
  printf '[threading]\n\nworker_pool/max_threads=%d\n' "$WORKERS" > "$ROOT/override.cfg"
fi
game() { XDG_DATA_HOME="$WORK" timeout "$1" xvfb-run -a -s "-screen 0 1426x648x24" "$GODOT" --path "$ROOT" --audio-driver Dummy "${@:2}"; }
stored() { find "$HOME_DIR/shader_cache" -name '*.cache' -printf '%P\n' 2>/dev/null | sort; }

begun=$(date +%s)
game "$START_LIMIT" --resolution 1426x648 -- "--first-start=$WORK" > "$WORK/start.log" 2>&1 &
wrapper=$!
until [ -e "$HOME_DIR/graphics_ready.cfg" ]; do
  kill -0 "$wrapper" 2>/dev/null || { echo "FAIL first start: not ready within $START_LIMIT s ($WORK/start.log)"; exit 1; }
  sleep 1
done
echo "FIRST START ready after $(($(date +%s) - begun)) s, $(stored | wc -l) shaders stored"
sleep 10  # on to the launch screen
pkill -f -- "--first-start=$WORK" || true
wait "$wrapper" 2>/dev/null || true
robot() { game "$ROBOT_LIMIT" --verbose --resolution 426x240 res://tools/robot/robot.tscn -- --autodrive --trace --preset="${PRESET:-HIGH}" --stuck=600 "$@"; }
robot --to=0 > "$WORK/empty.log" 2>&1 || true  # the engine stores one 2D shader of its own whenever it ends properly

bad=0
for set in "$@"; do
  part=(); range="${set#*:}"
  [ "$range" = "$set" ] || part=("--from=${range%-*}" "--to=${range#*-}")
  stored > "$WORK/before.txt"
  robot --set="${set%%:*}" "${part[@]}" --stay="${STAY:-5}" --deck="$WORK/$set.txt" > "$WORK/$set.log" 2>&1 || true
  grep -aq "SOAK DONE" "$WORK/$set.log" || { echo "FAIL $set: stood still or crashed ($WORK/$set.log)"; bad=1; }
  new="$(stored | comm -13 "$WORK/before.txt" - | cut -d/ -f1 | sort | uniq -c)"
  if [ -n "$new" ]; then echo "FAIL $set: compiled after the first start:"; echo "$new"; grep -a "^COMPILED" "$WORK/$set.log" | sort | uniq -c || true; bad=1
  else echo "OK $set: nothing new to compile"; fi
  "$GODOT" --headless --path "$ROOT" --script res://tools/gfx/build_deck.gd -- --missing "$WORK/$set.txt" 2>/dev/null | grep -a "^not in the deck" || true
done
exit $bad
