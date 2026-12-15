# Torque Riot

Original 3D kart-battle brawler for Android phones, played over local Wi-Fi or a phone hotspot
(2–8 players, bots fill empty slots). Built with Godot 4.7.2 (GDScript, Mobile renderer, Jolt).
Status: see `claude-progress.md` and `features.json`.

## Install the APK
1. Get `torque_riot-release.apk` (sent in the Claude app) or build it (see Developer commands).
2. On the phone, open the file. If Android asks, allow "Install unknown apps" for the app you
   opened it from (Files, Chrome…). Installing a newer build over an older one keeps your settings
   as long as both were signed with the same key.
3. Every phone in a match needs the same build (the lobby refuses different versions).
4. Optional: `torque_riot-cinematic.apk` installs a second app, "Torque Riot Cinematic", next to the
   normal one: the same game with desktop-class lighting (Forward+), for comparing on your phone
   (Settings → Benchmark in both). It doesn't update itself.

## How to play
- Title → **Tap to start** → main menu: **Practice** (you + 5 bots), **Multiplayer (LAN)**,
  **Garage**, **Settings**, **Credits**.
- Drive: left thumb anywhere bottom-left = floating stick (up = gas, down = brake/reverse,
  sideways = steer). Right side: **FIRE**, **DRIFT** (hold through a turn, release for a boost —
  longer drifts give bigger boosts), **REAR** (next shot goes backwards), **BACK** (look behind).
  **II** (top left) pauses; in a LAN match the race keeps going.
- Grab green **Scrap Crates** for a random weapon. Each weapon has a forward shot and a rear
  ("Flip-Fire") shot — the HUD shows both. Two armour plates: the second hit smashes you.
- Smash someone for a point. The **Bounty Crown** sits on the leader: smash them for +2.
  When you're smashed, your **Wreck Echo** ghost drives back to your spot — touch it to steal.
  **Harbor Shifts** (fog, rain, crane, blackout) change the yard every 45 s.
- Modes: Scrap Brawl (most smashes), Crew Brawl (teams), Beacon Hold (hold the beacon for 60 s),
  plus Bolt Rush (grab bolts; a hit drops half), Last Engine Running (3 lives, last kart wins),
  Upgrade Ladder (each smash upgrades your weapon; win with the last one) and Tick Tock (pass the
  bomb by ramming before it blows).
- Garage: pick your car — the Scrap Kart, six road cars (Nordvind, Monarque, Fulmine, Apex F,
  Vento Arte, Albion: our own designs in the style of famous hypercar classes, no real badges) or
  the Let's Go Convertible meme car, which shouts "Let's go!" on every smash and respawn (use your
  own sound file from the Garage). Every car has the same hitbox and handling. Also: driver name,
  paint, hood decal and horn (it honks when you smash someone). Everyone
  in a LAN match sees your look.
- Settings: graphics preset (LOW/MEDIUM/HIGH/ULTRA) + advanced options and a 60 s benchmark,
  audio volumes, **touch layout editor** (drag buttons, resize, opacity, left-handed mirror) and
  accessibility (colour-blind crew palettes, UI scale, shake/flash, captions, hold-or-toggle Drift
  and Rear, reduced motion). Keyboard and gamepad also work (Esc / Start = pause).

## Host and join a LAN game
- Like a local party game: one phone turns on its **Wi-Fi hotspot**, the others join that
  hotspot, and the hotspot phone usually hosts. A home Wi-Fi works too (not guest/college Wi-Fi).
- Host: Multiplayer → **Host a game**. The lobby shows your IP ("Others join with your IP: …")
  and the match rules (mode, time, score limit, lives, bots, crews, Glass Hull, weapons, shifts).
- Join: Multiplayer → your host appears under "Games on this network" with players and ping —
  tap it. If it doesn't appear, type the host's IP in **Join by IP**.
- Host taps **Start match**. Trouble? See `docs/LAN_TROUBLESHOOTING.md`.

## Two-window test on one laptop
1. Install Godot 4.7.2 (standard, not .NET) and open this project folder once so it imports.
2. Editor: Debug → Customize Run Instances… → "Enable Multiple Instances", 2. Press Play (F5).
3. Window 1: Multiplayer → Host a game. Window 2: Multiplayer → pick the host (or Join by IP
   `127.0.0.1`). Window 1: Start match. Drive with WASD/arrows, Shift = drift, J = fire.

## Developer commands
See `CLAUDE.md` (build, tests, LAN test, screenshots). Exports:
- `scripts/setup_android.sh` once, then `scripts/export.sh android-debug` or `android-release`.
- `scripts/export.sh linux-server` → `builds/linux/torque_riot_server.x86_64`, a headless
  Linux build for the LAN test (`scripts/run_lan_test.sh --binary builds/linux/torque_riot_server.x86_64`)
  or a laptop/Linux dedicated host: `torque_riot_server.x86_64 --headless -- --server --expect=2`.
