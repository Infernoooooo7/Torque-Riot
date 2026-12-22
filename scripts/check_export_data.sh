#!/usr/bin/env bash
# Usage: scripts/check_export_data.sh [exported .apk | binary | .pck]  (default: the Linux server build)
# Every array in data/**/*.tres must be the same in the export as in the source (Godot 4.7.2 can lose
# them silently; tests run from source and never see it).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
PACK="$(realpath "${1:-$ROOT/builds/linux/torque_riot_server.x86_64}")"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
cp "$ROOT/tools/export_data_probe.gd" "$T/probe.gd"
timeout 60 "$GODOT" --headless --path "$ROOT" --script "$T/probe.gd" 2>/dev/null | grep '^PROBE' | sort >"$T/source" || true
if [[ "$PACK" == *.apk ]]; then  # an APK carries the project as files under assets/
  mkdir "$T/apk"; unzip -q "$PACK" 'assets/*' -d "$T/apk"; [ -f "$T/apk/assets/project.binary" ] || { echo "no project in the APK"; exit 1; }
  timeout 60 "$GODOT" --headless --path "$T/apk/assets" --script "$T/probe.gd" 2>/dev/null | grep '^PROBE' | sort >"$T/export" || true
else
  (cd "$T" && timeout 60 "$GODOT" --headless --main-pack "$PACK" --script "$T/probe.gd" 2>/dev/null | grep '^PROBE' | sort >"$T/export" || true)
fi
N=$(wc -l <"$T/source")
[ "$N" -gt 50 ] || { echo "EXPORT DATA: probe failed on the source ($N lines)"; exit 1; }
if diff "$T/source" "$T/export" >"$T/diff"; then echo "EXPORT DATA: OK ($N arrays identical)"; else
  echo "EXPORT DATA: DIFFERENT"; head -20 "$T/diff"; exit 1; fi
