#!/usr/bin/env bash
# Idempotent setup: Godot 4.7.2 binary + export templates, then headless import.
# --skies: also the 8K skies a release ships (360 MB, not in git; their first import takes about 20 minutes).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VER="4.7.2-stable"
TPL_DIR="$HOME/.local/share/godot/export_templates/4.7.2.stable"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v${VER}_linux.x86_64}"
BASE="https://github.com/godotengine/godot/releases/download/${VER}"

if [ ! -x "$GODOT" ]; then
  echo "[init] downloading Godot ${VER}"
  mkdir -p "$ROOT/tools/godot"
  curl -sSfL -o "$ROOT/tools/godot/godot.zip" "$BASE/Godot_v${VER}_linux.x86_64.zip"
  unzip -oq "$ROOT/tools/godot/godot.zip" -d "$ROOT/tools/godot" && rm "$ROOT/tools/godot/godot.zip"
fi

if [ ! -f "$TPL_DIR/android_debug.apk" ] || [ ! -f "$TPL_DIR/linux_release.x86_64" ]; then
  echo "[init] downloading export templates (large)"
  mkdir -p "$TPL_DIR"
  TPZ="$ROOT/tools/godot/templates.tpz"
  curl -sSfL -o "$TPZ" "$BASE/Godot_v${VER}_export_templates.tpz"
  unzip -oqj "$TPZ" 'templates/linux_*x86_64' 'templates/android_*' 'templates/version.txt' -d "$TPL_DIR"
  rm -f "$TPZ"
fi

if [ "${1:-}" = "--skies" ]; then
  python3 "$ROOT/tools/fetch_assets.py" --manifest assets/manifest.json
  python3 "$ROOT/tools/fix_texture_imports.py"
fi

touch "$ROOT/tools/godot/.gdignore"
echo "[init] importing project"
LOG="$(mktemp)"
"$GODOT" --headless --path "$ROOT" --import >"$LOG" 2>&1 || { cat "$LOG"; exit 1; }
if grep -E "^(ERROR|SCRIPT ERROR)" "$LOG"; then echo "[init] import reported errors"; exit 1; fi
echo "[init] ok ($("$GODOT" --headless --version))"
