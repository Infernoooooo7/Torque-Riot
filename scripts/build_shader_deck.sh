#!/usr/bin/env bash
# Rebuilds data/shader_deck.tres, the list of shaders a phone compiles once after an update (src/gfx/shader_prep.gd).
# The test robot plays the whole game in a real renderer and writes down every shader it meets. Run it after
# adding or changing materials (tests/unit/test_shader_prep.gd says when), then scripts/check_shaders.sh.
# Usage: scripts/build_shader_deck.sh [folder for the notes]    (about an hour on 4 cores; don't edit src/ meanwhile)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
OUT="${1:-$(mktemp -d)}"; mkdir -p "$OUT"
PLAYER="godot/app_userdata/Torque Riot"
# A shader the list doesn't have yet could still lock the tour up: more workers make that unlikely.
[ ! -e "$ROOT/override.cfg" ] || { echo "override.cfg exists: move it away first"; exit 1; }
trap 'rm -f "$ROOT/override.cfg"' EXIT
printf '[threading]\n\nworker_pool/max_threads=16\n' > "$ROOT/override.cfg"
game() { timeout "$1" xvfb-run -a -s "-screen 0 640x360x24" "$GODOT" --path "$ROOT" --resolution 426x240 --audio-driver Dummy "${@:2}"; }

if [ -e "$ROOT/data/shader_deck.tres" ]; then  # start from the shaders already listed, compiled
  XDG_DATA_HOME="$OUT/first" game 600 -- "--first-start=$OUT" > "$OUT/first.log" 2>&1 &
  for _ in $(seq 600); do [ -e "$OUT/first/$PLAYER/graphics_ready.cfg" ] && break; sleep 1; done
  sleep 5; pkill -f -- "--first-start=$OUT" || true; wait || true
fi
tour() {  # tour <set> <preset> <weather or ""> <seconds in each>
  local n="$1_${2%% *}${3:+_$3}"
  mkdir -p "$OUT/user_$n/$PLAYER"
  cp -r "$OUT/first/$PLAYER/shader_cache" "$OUT/user_$n/$PLAYER/" 2>/dev/null || true
  XDG_DATA_HOME="$OUT/user_$n" game 3600 res://tools/robot/robot.tscn -- --autodrive --set="$1" --preset="$2" ${3:+--only="$3"} \
    --stay="$4" --stuck=600 --deck="$OUT/$n.txt" > "$OUT/$n.log" 2>&1 || true
  grep -a "SOAK DONE" "$OUT/$n.log" || { echo "tour $n did not finish: $OUT/$n.log"; return 1; }
}
export -f tour game; export ROOT GODOT OUT PLAYER
printf '%s\n' "pages HIGH '' 5" "riot LOW '' 6" "redline LOW '' 7" "riot 'RTX UNLOCKED' '' 6" "redline 'RTX UNLOCKED' storm 7" "circuits HIGH '' 4" \
  "arcade HIGH '' 7" "cups HIGH storm 8" "redline MEDIUM rain 7" "free HIGH '' 7" "cups LOW '' 8" "pages LOW '' 5" \
  | xargs -d '\n' -P2 -I{} bash -c 'tour {}'
"$GODOT" --headless --path "$ROOT" --script res://tools/gfx/build_deck.gd -- "$OUT"/*.txt | grep -aE "^DECK|^never met|ERROR|WARNING"
