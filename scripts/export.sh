#!/usr/bin/env bash
# Usage: scripts/export.sh android-debug | android-release
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
TARGET="${1:-android-debug}"
mkdir -p "$ROOT/builds/android"
LOG="$(mktemp)"
rm -f "$ROOT/builds/android/torque_riot-debug.apk" "$ROOT/builds/android/torque_riot-release.apk"
case "$TARGET" in
  android-debug)
    OUT="$ROOT/builds/android/torque_riot-debug.apk"
    timeout 900 "$GODOT" --headless --path "$ROOT" --export-debug "Android" "$OUT" >"$LOG" 2>&1 || { cat "$LOG"; exit 1; } ;;
  android-release)
    OUT="$ROOT/builds/android/torque_riot-release.apk"
    if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ] && [ -f "$HOME/.android/torque_release.keystore" ]; then
      export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$HOME/.android/torque_release.keystore"
      export GODOT_ANDROID_KEYSTORE_RELEASE_USER="torqueriot"
      export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(cat "$HOME/.android/torque_release.pass")"
    fi
    : "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:?set release keystore env vars (see README) or run scripts/setup_android.sh}"
    timeout 900 "$GODOT" --headless --path "$ROOT" --export-release "Android" "$OUT" >"$LOG" 2>&1 || { cat "$LOG"; exit 1; } ;;
  *) echo "unknown target $TARGET"; exit 2 ;;
esac
if grep -E "^(ERROR|SCRIPT ERROR)" "$LOG"; then cat "$LOG"; exit 1; fi
[ -f "$OUT" ] || { cat "$LOG"; echo "no APK produced"; exit 1; }
echo "[export] $OUT ($(du -h "$OUT" | cut -f1))"
