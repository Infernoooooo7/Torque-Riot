#!/usr/bin/env bash
# Usage: scripts/screenshot.sh <name> [frames] [-- extra scene args]
#   greybox  -> M1 drive scene with an autodriving player kart
#   photo_mode -> Practice, Pause > Photo with depth of field, then a capture (PNG in user://photos)
# Renders with a real renderer: on the laptop it uses the GPU; in the container, Xvfb + lavapipe.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
NAME="${1:?name}"; FRAMES="${2:-180}"; shift || true; shift || true
[ "${1:-}" = "--" ] && shift
case "$NAME" in
  greybox) SCENE="res://src/main/drive_test.tscn"; EXTRA=(--autodrive "$@") ;;
  photo_mode) SCENE="res://src/main/drive_test.tscn"; EXTRA=(--autodrive --photo --photo-dof --seed=3 "$@") ;;
  *) SCENE="${SCENE:?set SCENE=res://... for custom shots}"; EXTRA=("$@") ;;
esac
RUN=("$GODOT" --path "$ROOT" --fixed-fps 60 res://tools/screenshot/screenshot_runner.tscn --
  "--scene=$SCENE" "--frames=$FRAMES" "--out=screenshots/$NAME.png" "${EXTRA[@]}")
if [ -z "${DISPLAY:-}" ] && command -v xvfb-run >/dev/null; then
  timeout 900 xvfb-run -a -s "-screen 0 1920x1080x24" "${RUN[@]}" 2>&1 | grep -E "SCREENSHOT|ERROR|PHOTO" || true
else
  timeout 900 "${RUN[@]}" 2>&1 | grep -E "SCREENSHOT|ERROR|PHOTO" || true
fi
test -f "$ROOT/screenshots/$NAME.png"
