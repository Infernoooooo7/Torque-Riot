# Manual tests (owner runs these; only the owner sets passes:true)

Steps are added as each milestone delivers the feature. Report results in chat as
"<id>: pass" or "<id>: fail — what happened".

## Setup (once)
- Laptop: install Godot 4.7.2 standard from godotengine.org; `git pull` the session branch; open the project.
- Phone: allow installing apps from unknown sources for the app you download the APK with.

## M0-09 — APK installs and launches
1. Download `torque_riot-debug.apk` from the Claude app message (M0) on the OnePlus 15R.
2. Open it; allow "install unknown apps" for that app if Android asks; tap Install.
3. Launch "Torque Riot".
4. Pass if: it opens in landscape full screen, shows orange "TORQUE RIOT / build 0.0.1 · mobile /
   <your phone model>" on a dark background, and doesn't crash for 30 s (rotate the phone too).

## M1-17 — Driving feel on the phone
(steps added in M1)

## M2-18 — Phone + laptop LAN match
## M2-19 — Two-window test on one laptop
## M3-18 — Combat feel on the phone
## M5-11 — Phone look check per preset
## M5-12 — MEDIUM at 60 fps benchmark
## M6-11 — Menus on the phone
