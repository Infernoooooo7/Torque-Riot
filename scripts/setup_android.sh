#!/usr/bin/env bash
# Idempotent Android export setup for the Linux container (no dl.google.com needed):
# JDK 17 + apksigner/zipalign/adb from Ubuntu packages, arranged as a minimal SDK layout,
# a debug keystore, and Godot editor settings pointing at them.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
SDK="${ANDROID_SDK_ROOT:-$HOME/android-sdk}"
BT_VER="35.0.0"

need=()
for b in java keytool apksigner zipalign adb; do command -v "$b" >/dev/null || need+=("$b"); done
if [ ${#need[@]} -gt 0 ]; then
  apt-get install -y -qq openjdk-17-jdk-headless apksigner zipalign adb >/dev/null
fi
JAVA_HOME="/usr/lib/jvm/java-17-openjdk-amd64"
[ -d "$JAVA_HOME" ] || JAVA_HOME="$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")"

mkdir -p "$SDK/build-tools/$BT_VER" "$SDK/platform-tools" "$SDK/cmdline-tools/latest/bin"
ln -sf "$(command -v apksigner)" "$SDK/build-tools/$BT_VER/apksigner"
ln -sf "$(command -v zipalign)" "$SDK/build-tools/$BT_VER/zipalign"
ln -sf "$(command -v adb)" "$SDK/platform-tools/adb"
# Godot only checks that sdkmanager exists for non-gradle exports.
printf '#!/bin/sh\necho "stub sdkmanager (container)"\n' > "$SDK/cmdline-tools/latest/bin/sdkmanager"
chmod +x "$SDK/cmdline-tools/latest/bin/sdkmanager"

KS="$HOME/.android/debug.keystore"
if [ ! -f "$KS" ]; then
  mkdir -p "$HOME/.android"
  keytool -genkeypair -v -keystore "$KS" -storepass android -alias androiddebugkey -keypass android \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi

# Release keystore for builds made in this container (never committed). For a store release, use
# your own keystore via GODOT_ANDROID_KEYSTORE_RELEASE_PATH/USER/PASSWORD instead.
RKS="$HOME/.android/torque_release.keystore"
RPASS_FILE="$HOME/.android/torque_release.pass"
if [ ! -f "$RKS" ]; then
  head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24 > "$RPASS_FILE"
  chmod 600 "$RPASS_FILE"
  RP="$(cat "$RPASS_FILE")"
  keytool -genkeypair -keystore "$RKS" -storepass "$RP" -alias torqueriot -keypass "$RP" \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Torque Riot,O=Torque Riot,C=US" >/dev/null 2>&1
fi

# Create editor settings once, then set the Android paths.
CFG_DIR="$HOME/.config/godot"
if ! ls "$CFG_DIR"/editor_settings-4*.tres >/dev/null 2>&1; then
  timeout 120 "$GODOT" --headless --path "$ROOT" --editor --quit >/dev/null 2>&1 || true
fi
SETTINGS="$(ls "$CFG_DIR"/editor_settings-4*.tres | head -1)"
python3 -I - "$SETTINGS" "$SDK" "$JAVA_HOME" "$KS" <<'PY'
import sys, re
path, sdk, java, ks = sys.argv[1:5]
text = open(path).read()
want = {
    "export/android/android_sdk_path": sdk,
    "export/android/java_sdk_path": java,
    "export/android/debug_keystore": ks,
    "export/android/debug_keystore_user": "androiddebugkey",
    "export/android/debug_keystore_pass": "android",
}
for key, val in want.items():
    line = f'{key} = "{val}"'
    pat = re.compile(r'^' + re.escape(key) + r' = .*$', re.M)
    text = pat.sub(line, text) if pat.search(text) else text.rstrip("\n") + "\n" + line + "\n"
open(path, "w").write(text)
print("editor settings:", path)
PY
echo "[android] ok: SDK=$SDK JAVA_HOME=$JAVA_HOME"
