# Updates (in-app updater, 0.12.3)

## How it works
- Every build is published as a **GitHub Release** of `infernoooooo7/torque-riot` (public repo, so the
  phone needs no token): tag `v<version>`, notes from `docs/release_notes/<version>.md`, asset
  `torque_riot.apk`. Publish with `scripts/publish_release.sh`.
- The game checks `releases/latest` on launch (Android, once per run, can be switched off) and from
  Settings > Updates. If the tag is newer than `config/version`, it shows the version, the notes and the
  size; **Update now** downloads the APK into the app's own storage and opens Android's installer.

## Automatic publishing (owner's choice, 2026-12-15)
`.github/workflows/release.yml` runs on GitHub whenever a new version lands on the game branch
(`project.godot` `config/version` changes) or by hand (Actions > Release > Run workflow): it builds the
signed APK with Godot 4.7.2, checks it is signed with the pinned key, and publishes Release `v<version>`
with `torque_riot.apk` and `docs/release_notes/<version>.md`. Versions already released are skipped.
It needs two repository secrets (Settings > Secrets and variables > Actions):
- `TORQUE_KEYSTORE_BASE64`: the release keystore as one line of base64 (`base64 -w0 torque_release.keystore`)
- `TORQUE_KEYSTORE_PASSWORD`: its password (store and key share it; alias `torqueriot`)
Until both exist the workflow stops with a message naming the missing secret, and nothing is published.
The cloud build session itself still may not create releases (GitHub answers 403); GitHub Actions does.

## Publishing by hand (fallback)
1. Open https://github.com/infernoooooo7/torque-riot/releases/new (on a laptop is easiest).
2. Tag: `v<version>` (e.g. `v1.0.2`), target the session branch; title `Torque Riot <version>`;
   paste `docs/release_notes/<version>.md` as the description.
3. Attach the APK you were sent, renamed to exactly `torque_riot.apk`. Publish (not draft, not pre-release).
From then on, every phone with an older build sees the update on launch and in Settings > Updates.

## What Android allows
- **No silent updates** for a sideloaded app. Android always shows the install prompt; the player taps
  Install. (Silent installs need the Play Store, a device-owner/MDM app, root, or Shizuku.)
- **First update only**: Android asks to allow "Install unknown apps" for Torque Riot (a settings
  toggle). After that each update is: Update now → Install (two taps) → Open.
- An update installs over the old app (keeping settings and profile) only if it is signed with the
  **same key** and has a **higher version code**.

## The signing key (important)
- Release builds are signed with `~/.android/torque_release.keystore` (password in
  `~/.android/torque_release.pass`, alias `torqueriot`) in the build container. Its SHA-256 is pinned
  in `scripts/release_key.sha256`; `publish_release.sh` refuses to publish anything else.
- The key is NOT in the repo (it must stay private). The owner has a backup (sent 2026-12-16) and the
  same key lives in the repository secrets above. If the build container is replaced, restore it from
  that backup, or every phone must uninstall and reinstall once.
- Restore: put the keystore at `~/.android/torque_release.keystore` and its password in
  `~/.android/torque_release.pass` (or set `GODOT_ANDROID_KEYSTORE_RELEASE_PATH/USER/PASSWORD`).

## Simpler alternative: Obtainium
Obtainium (open source, F-Droid/GitHub) tracks GitHub Releases and installs updates with one tap, with
no code in the game. Add the app with the repo URL `https://github.com/infernoooooo7/torque-riot`.
It needs the same releases and the same signing key; it adds a background check and notifications.
The in-app updater does the same job inside the game, so either works; both work together.
