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
1. Install the M1 APK (Torque Riot 0.1.0) over the old one.
2. Launch: you're in a dark greybox yard with 3 bot karts lapping. Top-left shows km/h.
3. Left thumb anywhere on the lower-left: floating stick. Up = gas, down = brake/reverse, left/right = steer.
4. Right side: FIRE (does nothing yet), DRIFT (hold), REAR (toggle, nothing yet), LOOK BACK (top right).
5. Try: full gas (should reach ~79 km/h in about 1.5 s); hold DRIFT while turning at speed — the label
   shows DRIFT T1/T2/T3 as it charges (0.8/1.6/2.4 s); release for BOOST; drive over the cyan strip for BOOST;
   jump a ramp; look back.
6. Report: pass/fail plus anything that feels off (too fast/slow, turning, drift, stick size/placement, FPS).

## M2-18 — Phone + laptop LAN match
## M2-19 — Two-window test on one laptop
## M3-18 — Combat feel on the phone
## M5-11 — Phone look check per preset
## M5-12 — MEDIUM at 60 fps benchmark
## M6-11 — Menus on the phone
