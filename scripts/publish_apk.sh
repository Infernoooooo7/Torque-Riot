#!/usr/bin/env bash
# Usage: scripts/publish_apk.sh [--dry-run]
# Publishes builds/android/torque_riot-release.apk (already exported and signed) as GitHub Release
# v<version>, so installed games update themselves. The build session may not create releases, so the
# APK goes to the branch "release-files" (one commit, replaced every time: it only ever holds the newest
# APK) and .github/workflows/publish.yml, running on GitHub, checks and publishes it. The signing key
# stays here. --dry-run: GitHub runs every check and publishes nothing.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; APK="$ROOT/builds/android/torque_riot-release.apk"
BRANCH=release-files; PIECE=45M; DRY=false; [ "${1:-}" = "--dry-run" ] && DRY=true
V="$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$ROOT/project.godot")"
[ -f "$APK" ] || { echo "export first: scripts/export.sh android-release"; exit 1; }
[ -f "$ROOT/docs/release_notes/$V.md" ] || { echo "write docs/release_notes/$V.md first"; exit 1; }
SDK="${ANDROID_SDK_ROOT:-$HOME/android-sdk}"; SIGNER="$(ls "$SDK"/build-tools/*/apksigner | sort -V | tail -1)"
CERT="$("$SIGNER" verify --print-certs "$APK" | sed -n 's/^.*certificate SHA-256 digest: //p' | sort -u)"
[ "$CERT" = "$(tr -d ' \n' < "$ROOT/scripts/release_key.sha256")" ] || { echo "REFUSING: signed by $CERT, not the pinned key"; exit 1; }
"$ROOT/scripts/check_release.sh" "$APK"  # on the release engine, as a phone runs it (2.18.1)
SRC="$(git -C "$ROOT" rev-parse HEAD)"; HERE="$(git -C "$ROOT" branch --show-current)"
git -C "$ROOT" fetch -q origin "$HERE"
git -C "$ROOT" merge-base --is-ancestor "$SRC" FETCH_HEAD || { echo "push this commit first"; exit 1; }
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
git -C "$T" init -q -b "$BRANCH"
for k in user.name user.email; do git -C "$T" config "$k" "$(git -C "$ROOT" config "$k")"; done
mkdir -p "$T/.github/workflows"; cp "$ROOT/.github/workflows/publish.yml" "$T/.github/workflows/"
split -b "$PIECE" -d "$APK" "$T/apk.part-"
SHA="$(sha256sum "$APK" | cut -d' ' -f1)"
printf '{"version": "%s", "source_commit": "%s", "sha256": "%s", "size": %s, "dry_run": %s}\n' \
  "$V" "$SRC" "$SHA" "$(stat -c %s "$APK")" "$DRY" > "$T/release.json"
git -C "$T" -c core.compression=0 add -A
git -C "$T" commit -qm "Signed APK $V$([ "$DRY" = true ] && echo ' (dry run)')"
git -C "$T" -c core.compression=0 push -q --force "$(git -C "$ROOT" remote get-url origin)" "$BRANCH:$BRANCH"
echo "[publish] $V sent to $BRANCH (dry run: $DRY, sha256 $SHA). GitHub's Publish job takes it from here."
