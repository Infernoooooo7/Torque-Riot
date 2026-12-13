# Torque Riot

Original 3D kart-battle brawler for Android phones, played over local Wi-Fi or a phone hotspot
(2–8 players). Built with Godot 4.7.2 (GDScript, Mobile renderer, Jolt physics).
Status: in development, milestone by milestone (see `claude-progress.md` and `features.json`).

## Play on your phone
1. Install the latest APK (sent in the Claude app, or build it: `scripts/setup_android.sh && scripts/export.sh android-debug`).
2. Main menu → **Practice** to drive with bots, or **Multiplayer (LAN)** to host or join.
3. Controls: left thumb anywhere bottom-left = floating stick (up = gas, down = brake/reverse,
   left/right = steer). Right side: FIRE, DRIFT (hold while turning, release to boost), REAR (toggle:
   next shot goes backwards), BACK (look behind).

## Host and join a LAN game
- All devices on the same Wi-Fi or the host's phone hotspot (best: hotspot — no client isolation).
- Host: Multiplayer → **Host a game**. The lobby shows your IP ("Others join with your IP: …").
- Join: Multiplayer → your host appears under "Games on this network" with player count and ping;
  tap it. If it doesn't appear, type the host's IP in **Join by IP**.
- Host taps **Start match**. Up to 8 karts (empty slots can be bots: set "Bots" in the lobby).
- Trouble? See `docs/LAN_TROUBLESHOOTING.md`.

## Two-window test on one laptop (M2-19)
1. Install Godot 4.7.2 (standard, not .NET) and open this project folder once so it imports.
2. In the editor: Debug → Customize Run Instances… → enable "Enable Multiple Instances", set 2.
   Press Play (F5): two windows open.
3. Window 1: Multiplayer → Host a game. Window 2: Multiplayer → the host shows up in the list
   (or type `127.0.0.1` in Join by IP) → join. Window 1: Start match.
4. Drive in window 2 (WASD/arrows, Shift = drift): the kart moves in both windows.
   Close window 1: window 2 returns to the menu saying the host left.
   Command-line alternative (Linux/macOS): `godot --path . &` twice.

## Developer commands
See `CLAUDE.md` (build, tests, LAN test, screenshots, export). Headless dedicated host:
`godot --headless --path . -- --server --expect=2 --duration=180`.
