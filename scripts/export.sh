#!/usr/bin/env bash
# Usage: scripts/export.sh android-debug | android-release | android-cinematic | linux-server
#   android-cinematic: the Forward+ "Cinematic" test build (0.14.4), own package, release-signed
#   linux-server: headless dedicated-server build for LAN tests / a laptop host (not shipped)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
TARGET="${1:-android-debug}"
mkdir -p "$ROOT/builds/android" "$ROOT/builds/linux"
LOG="$(mktemp)"
# The exporter caches converted resources by the .tres file alone: a changed script default leaves stale,
# even empty, data in the build. Seconds to rebuild, so never trust it.
rm -rf "$ROOT/.godot/exported"
case "$TARGET" in
  android-debug)
    OUT="$ROOT/builds/android/torque_riot-debug.apk"
    rm -f "$OUT"
    timeout 900 "$GODOT" --headless --path "$ROOT" --export-debug "Android" "$OUT" >"$LOG" 2>&1 || { cat "$LOG"; exit 1; } ;;
  android-release|android-cinematic)
    OUT="$ROOT/builds/android/torque_riot-release.apk"
    PRESET="Android"
    for sky in "$ROOT"/assets/hdri/*_2k.hdr; do  # not in git: scripts/init.sh --skies
      [ -f "${sky/_2k/_8k}" ] || { echo "the 8K skies are missing: scripts/init.sh --skies"; exit 1; }
    done
    if [ "$TARGET" = android-cinematic ]; then OUT="$ROOT/builds/android/torque_riot-cinematic.apk"; PRESET="Android Cinematic"; fi
    rm -f "$OUT"
    if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ] && [ -f "$HOME/.android/torque_release.keystore" ]; then
      export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$HOME/.android/torque_release.keystore"
      export GODOT_ANDROID_KEYSTORE_RELEASE_USER="torqueriot"
      export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(cat "$HOME/.android/torque_release.pass")"
    fi
    : "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:?set release keystore env vars (see README) or run scripts/setup_android.sh}"
    timeout 900 "$GODOT" --headless --path "$ROOT" --export-release "$PRESET" "$OUT" >"$LOG" 2>&1 || { cat "$LOG"; exit 1; } ;;
  linux-server)
    OUT="$ROOT/builds/linux/torque_riot_server.x86_64"
    rm -f "$OUT"
    # Debug template: it is a test/host tool, and the 4.7.2 release template logs a spurious
    # "disconnect a nonexistent connection ... tree_exited" engine error at quit.
    timeout 900 "$GODOT" --headless --path "$ROOT" --export-debug "Linux Server" "$OUT" >"$LOG" 2>&1 || { cat "$LOG"; exit 1; } ;;
  *) echo "unknown target $TARGET"; exit 2 ;;
esac
if grep -E "^(ERROR|SCRIPT ERROR)" "$LOG"; then cat "$LOG"; exit 1; fi
[ -f "$OUT" ] || { cat "$LOG"; echo "no build produced"; exit 1; }
"$ROOT/scripts/check_export_data.sh" "$OUT"  # every data array in the build = the source (2.0)
echo "[export] $OUT ($(du -h "$OUT" | cut -f1))"
