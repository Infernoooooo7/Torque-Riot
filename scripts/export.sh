#!/usr/bin/env bash
# Usage: scripts/export.sh android-debug | android-release | linux-server | windows
#   windows: PC build (Forward+, EPIC preset) -> builds/windows/TorqueRiot.exe + a zip to send
#   linux-server: headless dedicated-server build for LAN tests / a laptop host (not shipped)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
TARGET="${1:-android-debug}"
mkdir -p "$ROOT/builds/android" "$ROOT/builds/linux" "$ROOT/builds/windows"
LOG="$(mktemp)"
case "$TARGET" in
  android-debug)
    OUT="$ROOT/builds/android/torque_riot-debug.apk"
    rm -f "$OUT"
    timeout 900 "$GODOT" --headless --path "$ROOT" --export-debug "Android" "$OUT" >"$LOG" 2>&1 || { cat "$LOG"; exit 1; } ;;
  android-release)
    OUT="$ROOT/builds/android/torque_riot-release.apk"
    rm -f "$OUT"
    if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ] && [ -f "$HOME/.android/torque_release.keystore" ]; then
      export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$HOME/.android/torque_release.keystore"
      export GODOT_ANDROID_KEYSTORE_RELEASE_USER="torqueriot"
      export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(cat "$HOME/.android/torque_release.pass")"
    fi
    : "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:?set release keystore env vars (see README) or run scripts/setup_android.sh}"
    timeout 900 "$GODOT" --headless --path "$ROOT" --export-release "Android" "$OUT" >"$LOG" 2>&1 || { cat "$LOG"; exit 1; } ;;
  linux-server)
    OUT="$ROOT/builds/linux/torque_riot_server.x86_64"
    rm -f "$OUT"
    # Debug template: it is a test/host tool, and the 4.7.2 release template logs a spurious
    # "disconnect a nonexistent connection ... tree_exited" engine error at quit.
    timeout 900 "$GODOT" --headless --path "$ROOT" --export-debug "Linux Server" "$OUT" >"$LOG" 2>&1 || { cat "$LOG"; exit 1; } ;;
  windows)
    OUT="$ROOT/builds/windows/TorqueRiot.exe"
    rm -f "$OUT"
    timeout 900 "$GODOT" --headless --path "$ROOT" --export-release "Windows" "$OUT" >"$LOG" 2>&1 || { cat "$LOG"; exit 1; } ;;
  *) echo "unknown target $TARGET"; exit 2 ;;
esac
if grep -E "^(ERROR|SCRIPT ERROR)" "$LOG"; then cat "$LOG"; exit 1; fi
[ -f "$OUT" ] || { cat "$LOG"; echo "no build produced"; exit 1; }
echo "[export] $OUT ($(du -h "$OUT" | cut -f1))"
if [ "$TARGET" = "windows" ]; then
  VER="$(grep -m1 'config/version=' "$ROOT/project.godot" | cut -d'"' -f2)"
  ZIP="$ROOT/builds/windows/TorqueRiot-$VER-windows.zip"
  rm -f "$ROOT"/builds/windows/*.zip
  (cd "$ROOT/builds/windows" && python3 -c "import zipfile,sys; z=zipfile.ZipFile(sys.argv[1],'w',zipfile.ZIP_DEFLATED); z.write('TorqueRiot.exe'); z.close()" "$ZIP")
  echo "[export] $ZIP ($(du -h "$ZIP" | cut -f1))"
fi
