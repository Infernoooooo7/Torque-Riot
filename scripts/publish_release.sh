#!/usr/bin/env bash
# Usage: scripts/publish_release.sh
# Builds the signed release APK and publishes it as a GitHub Release of this repo: tag v<version>
# (project.godot config/version), notes from docs/release_notes/<version>.md, asset torque_riot.apk.
# The in-app updater (Settings > Updates, and on launch) and Obtainium both read these releases.
# Refuses to publish if the APK is not signed with the pinned release key (scripts/release_key.sha256):
# Android only installs an update over the old app when the signing key is the same.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO="${REPO:-infernoooooo7/torque-riot}"
VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$ROOT/project.godot")"
NOTES="$ROOT/docs/release_notes/$VERSION.md"
APK="$ROOT/builds/android/torque_riot-release.apk"
[ -n "$VERSION" ] || { echo "no config/version in project.godot"; exit 1; }
[ -f "$NOTES" ] || { echo "write $NOTES first (what's new, shown in the game)"; exit 1; }
"$ROOT/scripts/export.sh" android-release
CERT="$(apksigner verify --print-certs "$APK" | sed -n 's/^.*certificate SHA-256 digest: //p' | sort -u)"
PINNED="$(tr -d ' \n' < "$ROOT/scripts/release_key.sha256")"
if [ "$CERT" != "$PINNED" ]; then
  echo "REFUSING: APK signed by $CERT, expected $PINNED. A new key would not install over the app on"
  echo "the phone. Restore the release keystore backup (see docs/UPDATES.md)."
  exit 1
fi
if gh api "repos/$REPO/releases/tags/v$VERSION" >/dev/null 2>&1; then
  echo "release v$VERSION already exists: bump config/version (and version/code) first"; exit 1
fi
COMMIT="$(git -C "$ROOT" rev-parse HEAD)"
git -C "$ROOT" fetch -q origin "$(git -C "$ROOT" branch --show-current)" || true
git -C "$ROOT" merge-base --is-ancestor "$COMMIT" FETCH_HEAD || { echo "push this commit first"; exit 1; }
ID="$(gh api -X POST "repos/$REPO/releases" -f tag_name="v$VERSION" -f target_commitish="$COMMIT" \
  -f name="Torque Riot $VERSION" -F body=@"$NOTES" -f make_latest=true --jq .id)"
gh api -X POST -H "Content-Type: application/vnd.android.package-archive" \
  "https://uploads.github.com/repos/$REPO/releases/$ID/assets?name=torque_riot.apk" --input "$APK" --jq .browser_download_url
echo "[release] v$VERSION published: https://github.com/$REPO/releases/tag/v$VERSION"
