# Torque Riot — agent guide

Original 3D kart-battle LAN brawler for **Android** (Godot 4.7.2, GDScript, Mobile renderer, Jolt).
Spec: SPEC.md. Features + acceptance: features.json. Decisions: DECISIONS.md.

## Start of every session
1. Read claude-progress.md, `git log -10 --oneline`, features.json.
2. Run `scripts/init.sh` then `scripts/run_tests.sh`; confirm a clean baseline before changing anything.

## Commands
- Godot: `tools/godot/Godot_v4.7.2-stable_linux.x86_64` (gitignored; `scripts/init.sh` downloads it).
- UI: one theme `ui/theme.tres`, rebuilt by `$GODOT --headless --path . --script res://tools/ui/build_theme.gd`.
  Laptop: install Godot 4.7.2 standard (non-.NET) + export templates from godotengine.org.
- Import: `$GODOT --headless --path . --import`
- Tests: `scripts/run_tests.sh [filter]` (runner: tests/run_tests.gd); whole suite in ~2 min: `scripts/run_tests_parallel.sh`
- REDLINE (car racing mode): read docs/redline/CONTRACT.md first
- LAN test: `scripts/run_lan_test.sh [--scenario name]` (headless host + clients on 127.0.0.1)
- Screenshots: `scripts/screenshot.sh <name>` (Xvfb + lavapipe; look at the PNGs and describe them)
- After adding or changing a material or shader: `scripts/build_shader_deck.sh`, then `scripts/check_shaders.sh` (why: GRAPHICS_PROGRESS.md)
- Android APK: `scripts/setup_android.sh` once (JDK + apksigner via apt, debug keystore), then
  `scripts/export.sh android-debug|android-release` → builds/android/; `linux-server` → builds/linux/ (LAN test `--binary`)
- `scripts/check_release.sh`: plays the exported APK on the release engine (the editor engine hides faults; list `res://` folders with ResourceLoader, never DirAccess)
- Publish every build: notes in docs/release_notes/<version>.md, then `scripts/publish_release.sh` (GitHub Release; in-app updater; key pinned, docs/UPDATES.md)
- Assets: `python3 tools/fetch_assets.py --manifest assets/manifest.json` then `python3 tools/fix_texture_imports.py` (mobile: compressed + mipmaps); `$GODOT --headless --path . --script res://tools/license_check_cli.gd -- [--credits]`

## Coding conventions
- Static typing everywhere (`var x: float`, typed function signatures). Signals over polling.
- No magic numbers outside `data/` resources (tuning, weapons, modes, graphics presets) and `src/net/net_constants.gd`.
- Gameplay reads only InputFrames (touch, keyboard, gamepad, bots, tests all produce them).
- Host is authoritative. Reliable RPCs only for discrete events; snapshots are unreliable_ordered.
- Simulation in `_physics_process` at 60 Hz only; nothing frame-rate dependent.
- One UI theme: `res://ui/theme.tres`.

## Testing rules
- Failing test first, then code. Tests drive the game through input, never by setting positions
  (spawn setup excepted). Networking is verified with separate processes, not one process.
- "Done" = milestone tests pass in this session + features.json evidence (command + result).
- features.json: only change `passes` and `evidence`. `passes` is false, true, or
  "needs_manual_check" (verify="manual" entries; steps in MANUAL_TESTS.md). Only the owner sets
  manual entries to true. Never weaken/delete a feature or test; ask the owner instead.

## Assets and licensing
- Allowed: CC0, MIT, OFL fonts, royalty-free with recorded terms, `original` (made here). Forbidden: NC, unknown, ripped.
- Every file under assets/ needs an entry in assets/licenses.json (test enforces). Raw zips in
  assets/raw/ are gitignored. Never copy names/art/UI from existing games.

## Git
- Commit at the end of every milestone ("M<n>: <summary>") and stable checkpoints; push to the
  session branch. Never commit builds/, tools/godot/, assets/raw/.
- If the same fix fails twice: stop, write what you learned in claude-progress.md, tell the owner.
