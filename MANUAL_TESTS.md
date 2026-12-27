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
1. Laptop: `git pull` the session branch, open the project in Godot 4.7.2, press Play.
   Phone: install the M2 APK (0.2.0). Both on the same Wi-Fi (or laptop on the phone's hotspot).
2. Laptop: Multiplayer → Host a game (allow the Windows Firewall prompt on Private networks).
3. Phone: Multiplayer → the laptop's game should appear in the list with players and ping; tap it.
   If not, type the IP shown in the laptop lobby into Join by IP.
4. Laptop: set Bots to 2, Start match. Drive on both: each sees the other kart move smoothly.
5. Close the game on the laptop: the phone returns to the menu saying the host left.
6. Swap roles: host on the phone, join from the laptop.
Report: pass/fail, whether discovery listed the game, how smooth the other kart looked, any lag.

## M2-19 — Two-window test on one laptop
Steps are in README.md ("Two-window test on one laptop"). Pass if both windows connect and the kart
driven in window 2 moves in window 1.
## M3-18 — Combat feel on the phone
1. Install the M3 APK (0.3.0). Main menu → Practice (you + 5 bots, 3-minute Scrap Brawl).
2. Drive into a green Scrap Crate: the weapon name and its FIRE / REAR+FIRE uses appear at the bottom.
3. Tap FIRE to use it forward; tap REAR (it lights up) then FIRE to use it backwards.
4. Get hit once: a plate comes off (HULL ■□). Second hit: smashed, 3 s respawn, 2 s SHIELD.
5. Smash someone: big "SMASHED <NAME>!" popup, kill feed line, phone vibrates, short camera shake.
6. Watch for orange rings on the ground (mortar shells landing): they should be easy to read and dodge.
7. At 0:00 the results podium shows awards; Rematch restarts.
8. Optional: same on LAN (host on hotspot, 1-2 phones join, bots fill the rest).
Report: pass/fail; weapons that feel weak/unfair; whether FIRE/REAR are comfortable; anything unreadable.
## M5-11 — Phone look check per preset
1. Install the M5 APK. Practice → look at the yard: wet asphalt with puddles reflecting the orange
   floodlights, containers, floodlight towers with faint light shafts, cranes over the water, skyline
   with blinking red lights, rain during Rain Squall.
2. Compare with `screenshots/preset_*.png` (rendered in the container with a software renderer — your
   phone should look the same or better). Change preset with three-finger tap (stats overlay shows
   the preset) — the Settings screen arrives in M6; until then the preset is MEDIUM.
3. Report: pass/fail + anything ugly (too dark? shafts/fog too strong? kart model?).

## M5-12 — MEDIUM at 60 fps benchmark
1. Settings → Graphics → "Run benchmark (60 s)". Don't touch the phone for ~62 s.
2. The result shows on screen: avg fps, 1% low, p99 ms, draw calls (also saved to the app's
   user://benchmarks/medium.json).
3. Pass if avg >= 58 fps and p99 <= 20 ms (SPEC §2). Report all four numbers either way.

## Baked lighting (LightmapGI) — not available yet (owner decision pending)
The yard is built in code when the match starts, so the editor has no meshes to bake: an editor
bake of `greybox_arena.tscn` finds nothing (found in the M5 review). The game lights the yard with
a reflection probe and tuned ambient light instead (DECISIONS audit). Getting a real bake needs a
tool that saves the yard as a static scene with lightmap UVs that you bake on the laptop. See
claude-progress.md, "Owner decisions".
## M6-11 — Menus on the phone
Install APK 0.6.0, then walk every screen with your thumbs (landscape, either way up):
1. Title → "Tap to start". Main menu: 6 buttons, nothing hidden under the notch/corners.
2. Garage: change name, paint, decal, horn (Test horn plays). The turntable kart updates live.
   Back, reopen the Garage: your choices are still there. Start Practice: your kart wears them.
3. Settings → each tab. Graphics: switch presets (the game should not stutter for long).
   Audio: drag Music to 0 (silence) and back. Controls → Edit touch layout: drag FIRE somewhere
   else, make it bigger, Save; start Practice: FIRE is where you put it. Try Left-handed.
   Accessibility: UI scale 1.3 makes menus bigger; Reduced motion makes menus fade without sliding.
4. Credits: lists the fonts, Poly Haven textures/HDRI and the project's own models.
5. In Practice: tap II (top left) → Paused. Settings from there, then Resume. Leave match → menu.
6. Android back gesture on any sub-screen goes back one screen (not out of the app).
Pass if text is readable at arm's length, every button is easy to hit with a thumb, and screen
changes feel quick (about 0.2 s), not sluggish or jumpy. Report anything that looks off (a
screenshot helps).

## UPD-02 — update on the phone (0.12.3+)
1. Install the 0.12.3 APK by hand one last time (it is the first build with the updater).
2. When a newer build is published, open the game: "Update available" shows the new version and notes.
3. Tap Update now. First time only: Android asks to allow installs from Torque Riot → allow → back.
4. Tap Install in Android's prompt; then Open. Settings > Updates shows the new version; your profile
   and settings are still there. Pass = all of that, with no uninstall.

## REAL-05b — Cinematic build frame rate (0.14.4)
1. Install torque_riot-cinematic.apk (installs next to Torque Riot; app name "Torque Riot Cinematic").
2. In each app: Settings → Benchmark (Cinematic app runs CINEMATIC; normal app: pick ULTRA first).
3. Report avg fps and 1% low from both, and whether the phone got hot.

## engines
(1.0.12) In Practice, pick each car in the Garage and press "Hear engine": eight different engines.
Race on any circuit with bots: on the launch you hear 3-4 quick upshifts (revs climb, drop, climb);
lift off at speed in the Albion or Fulmine and hear pops; in the Let's Go car hear the turbo whistle and
the blow-off sigh on a lift. Let a bot pass you: its engine rises in pitch as it comes, drops as it goes.
No clicks, warbling or stutter. Guns, crashes and the announcer are still clear over the engines.

## tyres
(1.0.13) Race any circuit: hold a drift and hear the tyres squeal (louder as it charges); clip the red
and white kerbs in a bend and hear them rumble; run wide past the road edge and hear the crunch. Pick
Harbor with Storm weather: the tyres hiss on the wet road; Desert with Storm (sandstorm): no hiss.

## high-refresh
(1.0.25) Settings > Graphics: Frame rate cap 120, Show FPS counter on. Start a race: the counter (top
right) should read about 120 FPS and 120 Hz. Try 165 and RTX UNLOCKED. If it reads 60 Hz, check the
phone's Display > Screen refresh rate (High) and Game Space frame-rate settings, then report the
second line of the counter (what the game asked Android for). Then tap Settings > Copy phone report and paste it.

## heat-guard
(HEAT-GUARD-PHONE) Settings > Graphics: Frame rate cap 120, Show FPS counter on, Heat guard on (the
default). Play races or battles for 10+ minutes without a break, ideally charging or in a warm room.
Watch the counter (top right): when the phone gets hot it should read "heat: limited to 90" (or "60"
when very hot) and the kill feed says "Phone is hot — frame rate limited to …" once that match. Let the
phone cool (menu, a few minutes): the counter returns to about 120 FPS with no heat note, at least 20 s
after it cooled. Then turn Heat guard off and repeat: the cap never drops. Report the highest limit you
saw, whether the phone still felt hot, and whether play felt smoother than a hot run with it off. Then tap Settings > Copy phone report and paste it.

## tilt-steering
(TILT-STEERING-PHONE) Settings > Controls: Steering Tilt. Hold the phone as you play and tap
"Calibrate (hold the phone as you play, tap)". Start a race: the stick zone reads "Tilt to steer".
Hold the phone level (as calibrated): the kart goes straight. Turn it like a wheel, right edge down:
the kart steers right; left edge down: left; small wobbles do nothing (dead zone). Touch the stick:
it only drives (push anywhere) and brakes/reverses (pull back); pushing it sideways never steers. Turn
the phone 180° so the screen flips and repeat: right edge down still steers right. Try Tilt
sensitivity low and high: high needs less tilt for full lock. Set Steering back to Stick: tilting does
nothing, the stick steers as before. Report: was the sign right in both orientations, how much tilt
felt right (sensitivity), any jitter or lag. (If steering is mirrored, sensor_x_sign in
data/tilt_tuning.tres flips it.) Then tap Settings > Copy phone report and paste it.

## phone-report
(PHONE-REPORT, any phone check: frame-rate unlock, heat guard, skies, photo gallery, tilt) After the
check, tap Settings > Graphics > Copy phone report: it says "Copied — paste it to the developer";
paste it into the message with your results. Nothing is sent by the game. "Show the report" shows
the same text in a box (screenshot it if pasting is awkward). Skies: the Textures line should read
"skies N/N loaded" (every sky loads). Photo gallery: after a Photo capture the Photos line counts it and says whether
it also reached the phone's Pictures folder.

## redline-physics
(REDLINE-PHYS-FEEL) Start a REDLINE race in the first car (Brisk RS), then again in the fastest one you
can pick. In each:
1. Straight road, full gas: small thumb movements make small corrections, the car never twitches.
2. Hold the stick fully over in a bend you enter fast: the car runs wide instead of spinning. Brake
   earlier: it holds the line.
3. Steer and tap Drift: the tail steps out and stays out while you steer into the bend; more stick =
   more angle. Let the stick go: the car straightens by itself. Hold Drift and flick the stick across:
   it swings into the other drift. Also try hard braking while steering.
4. Hold Fire (nitro): a clear kick, the view widens, the speed fades gently afterwards. With the tank
   above half, let go and press again at once: a stronger push (surge).
5. Brush a barrier at a shallow angle: you slide along it. Hit one head-on: you stop, and gas plus steer
   (or reverse) gets you away. Lean on a rival: both move, nobody spins or flies.
6. Settings: Screen shake 0 removes the shake, Reduced motion calms the lens; try chase, far and hood.
Report: which car, too nervous or too lazy steering, drift too easy or too hard to hold, nitro too weak
or too strong, camera too near, far, low or shaky, any moment you felt sick or lost the road. (Values:
data/redline/handling.tres.) Then tap Settings > Copy phone report and paste it.

## redline-show
(REDLINE-SHOW-FEEL) Start a REDLINE race with the sound on, then once more with headphones:
1. The fly-by shows the grid with names; a tap skips it. On the last light hold NITRO: "PERFECT START".
2. The car accelerates by itself. Steer, NITRO, DRIFT and BRAKE without looking at your thumbs. Let NITRO
   go with half a tank or more: the button says SURGE; press again at once.
3. At full speed: can you read place, speed and nitro at a glance? Are the streaks at the edges exciting
   or in the way?
4. Listen: the engine follows the revs and shifts, wind and tyres fit, passing cars whoosh, tunnels echo.
   The music gets fuller when someone is close, on nitro and on the last lap. (It was made and measured
   by a program; you are the first to hear it.)
5. Any stutter in the first race, when the sounds are being made? Is the second race different?
6. Cross the line: slow motion, the camera round the car, the card, then the rewards.
7. Settings: LOW, MEDIUM and HIGH; Reduced motion; Vibration 0; accelerate automatically off; the
   layout editor with "Buttons for: REDLINE"; left-handed.
Report: what you couldn't read, which sound is too loud, too quiet or ugly, and the phone report.

## redline-owner
(REDLINE-ADMIN-PHONE) Main menu > REDLINE > Owner. Type the owner key (dashes and capitals don't matter), a login
name and a password of at least 8 characters, twice; tap Save and sign in. Pass if: the field you type in is never
hidden behind the keyboard, "Checking…" lasts well under a second, and the yellow OWNER tag shows. Garage: every
car says Yours. Upgrades: every part says FREE. Owner: move a slider, tap Max all. Then Sign out: your own cars and
credits are back. Sign in again with name and password (no key). Try "Forgot password" once: it asks for the key.
Never paste the key or the password into a message or a screenshot.

## redline-tracks
(REDLINE-TRACK-LOOK) On the phone, MEDIUM: one race each on Neon Bay, Costa Alta and Glacier Pass, clear and storm.
1. Loading a circuit takes under about 4 s; no long freeze in the first seconds after the start.
2. Nothing pops in close by; no holes between road, verge and barriers; no flickering surfaces.
3. The road feels smooth at top speed; the car takes off over the Costa Alta crest just before the start straight and lands cleanly.
4. Neon Bay's wet road mirrors the signs; the tunnel strobes; no rain falls under roofs.
5. The frame rate holds 60 on MEDIUM all the way round (Copy phone report after a race).

## redline-lan
(REDLINE-LAN-PHONE) Two phones on the same Wi-Fi, LAN game, mode Redline, 2 laps, 3 bots. Drive side by side with the
other player for a while. Your car must answer the stick at once; the other car must glide, not twitch or jump; when you
touch, the bump may come a moment late but nobody should be thrown about. Hold the reset button (or K) for half a second:
you are set back rolling. At the end both phones show the same order and times.

## Menus 2.0.1
1. In 2.0.0 open the game (or Settings > Updates): it offers 2.0.1. Update now > Install. Your profile is kept.
2. The first screen asks RIOT or REDLINE. Open both; go through every tile, Settings tab, the garage and the lobby.
3. REDLINE > key icon: tap each box. Back stays visible; Done closes the keyboard.
4. Two races in each game with the FPS counter on, then Settings > Graphics > Copy phone report.

## REDLINE thumbs 2.0.2
1. REDLINE > Garage: swipe the row of cars starting on a car; reach the last one. Then use the arrows at its ends.
2. Race: LEFT and RIGHT stay where they are; slide the thumb from one to the other without lifting it.
3. Settings > Controls > REDLINE left thumb: Fixed stick. Its base must not move. Then try left-handed.
4. FPS counter on: it shows the frame rate only.

## REDLINE cars 2.0.3
1. REDLINE > Garage: step through all 20 cars. Each one appears quickly, looks right from every side, no holes.
2. Drive Tyrfing Vmax (owner login gives every car) on Neon Bay's long straight: it must stay controllable flat out.
3. Listen to Ionis E, Raijin NX and Tyrfing R: electric whine, hybrid V6, deep V8.

## REDLINE look 2.0.4
1. One race on each circuit on your usual graphics setting, FPS counter on. Compare the number with 2.0.3.
2. Neon Bay: lamps and signs slide over the car's roof and sides; the car keeps its colour. No flicker.
3. Costa Alta: drive through the village; walls, shutters and roof tiles look right close up, without shimmering.

## REDLINE Arcade 2.0.5
1. REDLINE > Arcade: play each of the four games once. The rules must be clear without asking anybody.
2. Knockout: "YOU ARE LAST" shows in time to do something about it. Drift Attack: is 90 seconds the right length?
3. Beat the Clock: how many gates with your usual car? Bronze is 8, silver 13, gold 18.
4. Career and Quick Race still play as before.

## REDLINE steering 2.0.7
1. One race on each circuit with the arrows. The car must answer at once, and small taps must not throw it about.
2. Compare a slow car (Brisk RS) with a fast one. Too twitchy or still too heavy? Say which car and circuit.
3. FPS counter on: after a few seconds of a slow race the picture may soften and the number must rise.

## RIOT with REDLINE's graphics 2.1.0
1. FPS counter on, usual graphics setting: one battle on Neon Bay, Jungle and Harbor. Then Settings > Graphics > Copy phone report.
2. Redline Cup: all four races. Roads, puddles and crowd look right, nothing flickers.
3. Garage: step through all 29 cars with the arrows. Each one appears quickly and its gun sits on the roof.
4. Two phones on 2.1.0 over Wi-Fi: each sees the other's REDLINE car and paint.

## Way back to the menu 2.1.1
1. REDLINE: finish a Quick Race with 7 rivals and a Knockout. Continue, then Garage / Arcade must lead back.
2. RIOT: finish a battle, a race and a time trial; Menu must lead back. Once more with the phone's Back gesture.

## 2.2.0 on the phone (PHONE-220)
1. REDLINE > Free Ride > Start. Drive through a glowing ring: the drive before it and the arrival should be smooth.
2. Quick Race, weather Storm, then Fog, on Crown City. Watch the frame rate.
3. Listen to a few matches and the menus: is the music liked, are any beeps left?
4. Settings > Copy phone report, and send it.

## 2.3.0 on the phone (PHONE-230)
1. Quick Race, weather Storm: the car must go where you steer.
2. Nitro: tap once, then again when the ring reaches the white mark (green flame), and twice quickly on a full bar (red flame).
3. Take an amber ramp and a blue one: slow motion for a moment, then a clean landing.
4. Settings > Steering > Auto steer: one race with it.
5. After 3 or 4 races, Settings > Copy phone report, and send it.

## 2.4.0 on the phone (PHONE-230 still open)
1. REDLINE > Arcade > Wreck Run: are the rivals fun to hunt, are they too rough or too tame?
2. Sakura Heights: watch the bamboo grove for stutter. Then Settings > Copy phone report, and send it.

## 2.5.0 on the phone (PHONE-250)
1. REDLINE > Quick Race with Traffic: Light, then Busy. Is it fun or in the way? Can you see the cars early enough?
2. Hit a van from behind on purpose, then at full nitro. Does the crash feel right?
3. Then Settings > Copy phone report, and send it.

## 2.6.0 on the phone (PHONE-260)
1. REDLINE > Arcade > Blue Lights, Normal. Too easy, too hard, or right? Were you ever caught unfairly?
2. Are the sirens pleasant and loud enough?
3. Then Settings > Copy phone report, and send it.

## 2.7.0 on the phone (PHONE-270)
1. REDLINE > Quick Race, Red Mesa, 3 laps. Hit a wall hard, scrape along another. Do the dents and scrapes look right, too much or too little?
2. Costa Alta: drive through the town gate and the coast tunnel. Does the stone look real at speed?
3. Then Settings > Copy phone report, and send it.

## 2.8.0 on the phone (PHONE-280)
1. RIOT > Battle, 5 bots, any map. Shoot a group of drums with a rival beside it, then ram one. Is the blast fair, and does it look and sound right?
2. Set off several at once. Does the picture stay smooth?
3. Look at the cover up close on Volcano, Underwater and Scrapyard. Real enough?
4. Then Settings > Copy phone report, and send it.

## 2.9.0 on the phone (PHONE-290)
1. REDLINE > Quick Race, Crown City, Time: Night. Can you see the road and the corners well enough? Is it too dark or too bright on the phone's screen?
2. The same circuit by day, and Neon Bay by day. Does the road look like real asphalt?
3. Glacier Pass, Night, Storm. Does it stay smooth?
4. Then Settings > Copy phone report, and send it.

## 2.10.0 on the phone (PHONE-2100)
1. REDLINE > Arcade > Time Trial, any circuit. Follow the pace car, then race your own ghost. Can you see it well, and is it ever in the way?
2. Are the medal times too easy, too hard, or right?
3. Glacier Pass and Crown City by day: do the mountains, the park and the walls look real? Does it stay smooth?
4. Then Settings > Copy phone report, and send it.

## 2.11.0 on the phone (PHONE-2110)
1. REDLINE > Daily Race. Finish in the top three: is the bonus paid once, and does the page say it is collected?
2. Is the lent car fun, and are the rivals a fair match?
3. Glacier Pass and Red Mesa by day: do the car in the gallery and the red rock look real? Does it stay smooth?
4. Then Settings > Copy phone report, and send it.

## 2.12.0 on the phone (PHONE-2120)
1. REDLINE > Garage > Paint. Try every pattern and finish, then change the pattern's colour. Is anything hard to press or slow?
2. Race with it. Do the pattern and finish look right on the road, and on the rivals?
3. Two phones: does the other phone see your livery?
4. Then Settings > Copy phone report, and send it.

## 2.13.0 on the phone (PHONE-2130)
1. REDLINE > Quick Race with rivals. On the results press Replay. Does it run smoothly, with sound, smoke and flames?
2. Try each camera, slow motion, another car, and drag the bar. Is anything hard to press?
3. Press the phone's Back during the replay. Are you at the results again, and does Race again work?
4. Then Settings > Copy phone report, and send it.

## 2.13.1 on the phone (PHONE-2131)
1. Open the game and tap RIOT. Does its home stay open? Go back and in again a few times, and into REDLINE.
2. Start a battle and a race. Do they start without a hitch?
3. If anything closes by itself: open the game again, tap the gear on the first screen (not RIOT), then Copy phone report, and send it. It now holds Android's own reason.

## 2.16.0 on the phone (PHONE-2160): RIOT opens, then graphics effects 9-12
A. Tap RIOT. A still picture and "Simple page" stand there: start a battle and a race. Does either close the game?
B. Settings > Copy phone report, and send it: the line "Android says" has the reason for the crash. "refresh request" says what became of 165 Hz.
0. First start after the update: "Preparing graphics" once. Settings > Graphics > Speed test: "REDLINE effect costs", then "RIOT effect
   costs". Do it on MEDIUM, then on HIGH: the mirror only exists on HIGH and up.
1. REDLINE, Glacier Pass and Red Mesa: haze in the valleys, light shafts in tunnels. Can you always see the next corner and the rivals?
2. REDLINE, Sakura Heights, driving towards the sun: do the leaves light up from behind? Does it look natural or too bright?
3. RIOT, Underwater: thin bands of light drift over the ground and cars, and stop in the shade. Calm, or distracting?
4. HIGH, RIOT, Neon Bay: the billboards and cars stand upside down in the wet ground. Anything in the wrong place, or flickering?
5. HIGH, REDLINE, Glacier Pass, the lake beside the start: does it carry the mountains?
6. HIGH, any match: does it stay at 60 fps? If not, which number does the speed test show for "Mirrors in water and wet ground"?
7. Settings > Copy phone report, and send it.

## 2.15.0 on the phone (PHONE-2150): graphics effects 5-8
0. Use the preset you play on. Settings > Graphics > Speed test: "REDLINE effect costs", then "RIOT effect costs".
1. RIOT, a day map: does each car sit on the ground with a soft shadow, and does the shadow fade when it jumps?
2. RIOT, Desert or Volcano, looking across the ground: do you see the same patch repeated anywhere?
3. REDLINE, Neon Bay: do only lamps, neon and flames glow? Anything white that glows but gives no light?
4. REDLINE by day (Crown City): do white cars, walls or clouds glow? They shouldn't.
5. Brake hard, in both games: do the brake lamps flare?
6. RIOT: a long drift, then let go: a flame at the exhaust and a short flash along the car. Pick up a shield: a blue flash.
7. Any car, near its edges against a dark road: a thin line of light, or does it look like plastic or like a drawn outline?
8. Settings > Copy phone report, and send it.

## 2.14.0 on the phone (PHONE-2140): graphics effects 1-4
0. First start after the update: a page "Preparing graphics" with a bar (the phone report says how long it took). Close the game and
   start it again: the page must not come back. Then tap RIOT: it opens.
1. Settings > Graphics > Speed test: "REDLINE effect costs", then "RIOT effect costs". Then "REDLINE benchmark". Use the preset you play on.
2. REDLINE by day (Red Mesa, Crown City): do the shadows on the road stay still as you drive, or does any flicker or pop up ahead?
3. The road right in front of the car: is the grain sharp up close and calm in the distance?
4. A tunnel and a bright sky (Costa Alta): can you see detail in both?
5. Neon Bay in the rain: does the road look wet, not like plastic?
6. RIOT, one day map and one night map: is anything too dark or too bright to play?
7. Settings > Copy phone report, and send it.

## 2.17.0 on the phone (PHONE-2170): bigger pictures
0. The download is several times larger: note roughly how long it takes on Wi-Fi, and that the install goes through.
1. REDLINE, Red Mesa, on HIGH: are the towers, the sand and the sky sharper? Does the race still load quickly?
2. RIOT, Desert and Harbor: same question for the ground close to the car.
3. Play three matches on three maps in a row: does the game stay open? Then Settings > Copy phone report, and send it (memory is in it).
4. Settings > Graphics > Speed test on MEDIUM and HIGH: still 60 fps?

## PHONE-2171: RIOT opens (2.17.1)
1. Tap RIOT. Expected: a page with a list on the left (Battle, Race, ...), no 3D car. The game stays open.
2. Start a battle, finish or leave it. Expected: back on the same page.
3. "Try the usual page" at the foot. If the game closes: open it again. Expected: a page "The game closed by itself". Press Copy report and paste it to the developer.
4. Close and open the game twice. Settings > Copy phone report still has the lines "Stopped by itself" and "Android says".

## PHONE-2180: roadsides and surfaces (2.18.0)
1. REDLINE, Costa Alta, HIGH: bushes, rocks and flowers beside the road. None on the road; none pop in or out, they shrink away with distance.
2. The same start twice, or on two phones: the same bushes in the same places.
3. RIOT race on Dune Sprint (desert) and on the underwater map: the same check.
4. Garage or a slow drive past a stone wall: stone and concrete have depth, dry road is matte, paint shows a faint film only in reflections.
5. Settings > Graphics > Speed test > Effect costs: note "Things beside the road" and "Roughness maps and smudges". Then Benchmark on MEDIUM and HIGH:
   60 fps or more is a pass (16.7 ms). Copy phone report and paste it in the chat.

## PHONE-2181: RIOT opens again (2.18.1)
1. Tap RIOT. Expected: the usual page with the 3D car, on the mode used last (Daily).
2. Race: a cup's name and picture stand between the arrows. Daily: today's track, car and gold time.
3. Start the daily race, leave it, close the game, open it again and tap RIOT: it opens.
