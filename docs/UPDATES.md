# Updates (in-app updater, 0.12.3)

## How it works
- Every build is published as a **GitHub Release** of `infernoooooo7/torque-riot` (public repo, so the
  phone needs no token): tag `v<version>`, notes from `docs/release_notes/<version>.md`, asset
  `torque_riot.apk`. Publish with `scripts/publish_release.sh`.
- The game checks `releases/latest` on launch (Android, once per run, can be switched off) and from
  Settings > Updates. If the tag is newer than `config/version`, it shows the version, the notes and the
  size; **Update now** downloads the APK into the app's own storage and opens Android's installer.

## Publishing by hand (until a build machine may publish)
The cloud build session is not allowed to create GitHub Releases (GitHub answers 403), so until that
changes nothing is published and the in-app check finds no release (1.0.2+ says "No update has been
published yet"; older builds showed "Update server said 404"). To publish a build yourself:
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
- The key is NOT in the repo (it must stay private). If the build container is replaced, the key has
  to be restored from the owner's backup, or every phone must uninstall and reinstall once.
- Restore: put the keystore at `~/.android/torque_release.keystore` and its password in
  `~/.android/torque_release.pass` (or set `GODOT_ANDROID_KEYSTORE_RELEASE_PATH/USER/PASSWORD`).

## Simpler alternative: Obtainium
Obtainium (open source, F-Droid/GitHub) tracks GitHub Releases and installs updates with one tap, with
no code in the game. Add the app with the repo URL `https://github.com/infernoooooo7/torque-riot`.
It needs the same releases and the same signing key; it adds a background check and notifications.
The in-app updater does the same job inside the game, so either works; both work together.
