#!/usr/bin/env bash
# Plays the finished APK's own files on the RELEASE engine. The editor's engine forgives what a phone doesn't: it finds
# files under their plain names, and stops a broken script with a message where the release engine closes the game
# (RIOT's crash, 2.13 to 2.18.0: Daily drew its race from a list that was empty only in the APK).
# Every home page is opened with every mode remembered, then the robot goes through the matches, without a picture.
# Usage: [STAY=s] [WHOLE=1, every match to its end] [KEEP=1, keep the logs] scripts/check_release.sh [apk] [robot set …]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APK="${1:-$ROOT/builds/android/torque_riot-release.apk}"; shift || true
ENGINE="${ENGINE:-$HOME/.local/share/godot/export_templates/4.7.2.stable/linux_release.x86_64}"
WORK="$(mktemp -d)"
if [ -n "${KEEP:-}" ]; then echo "logs: $WORK"; else trap 'rm -rf "$WORK"' EXIT; fi
unzip -q "$APK" 'assets/*' -d "$WORK"
GAME="$WORK/assets"
cp "$ENGINE" "$GAME/engine"; chmod +x "$GAME/engine"
mkdir -p "$GAME/tools"; cp -r "$ROOT/tools/robot" "$ROOT/tools/gfx" "$GAME/tools/"
[ $# -gt 0 ] || set -- riot cups circuits redline arcade
FAILED=0
# play <name> <last line wanted> <menu mode> <scene> <arguments …>: this engine takes no scene, an override.cfg does
play() {
  local name="$1" want="$2" mode="$3" scene="$4"; shift 4
  local user="$WORK/user_$name/godot/app_userdata/Torque Riot" log="$WORK/$name.log" code=0
  mkdir -p "$user"; printf '[profile]\n\nmenu_mode="%s"\npractice_mode="scrap_brawl"\n' "$mode" > "$user/settings.cfg"
  printf '[application]\n\nrun/main_scene="%s"\n' "$scene" > "$GAME/override.cfg"
  (cd "$GAME" && XDG_DATA_HOME="$WORK/user_$name" timeout 1500 ./engine --headless --audio-driver Dummy --fixed-fps 60 -- "$@") > "$log" 2>&1 || code=$?
  if grep -aq "$want" "$log" && ! grep -aqE "SCRIPT ERROR|signal 11|Parse Error" "$log" && [ "$code" != 139 ]; then
    echo "OK   $name"
  else
    FAILED=1; echo "FAIL $name (exit $code)"; tail -5 "$log" | cut -c1-200; grep -a "place" "$user/black_box.cfg" 2>/dev/null || true
  fi
}
for m in battle race trial daily wifi; do play "home_$m" "ROUNDS DONE" "$m" res://tools/robot/riot_home.tscn --rounds=6; done
for s in "$@"; do play "$s" "SOAK DONE" battle res://tools/robot/robot.tscn --set="$s" --stay="${STAY:-10}" --autodrive ${WHOLE:+--whole}; done
[ "$FAILED" = 0 ] && echo "RELEASE CHECK: OK" || { echo "RELEASE CHECK: FAILED"; exit 1; }
