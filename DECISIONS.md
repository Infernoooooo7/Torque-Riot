# Decisions

One line per notable decision: date — decision — reason.

- 2026-12-12 — Ship target is Android only (owner); no Windows/Linux/iOS release builds — owner wants a mobile game; Linux headless kept for tests and `--server`.
- 2026-12-12 — Mobile renderer for all presets instead of Forward+ — Forward+ is too heavy for phones; desktop-only effects get mobile replacements (SPEC §8.1).
- 2026-12-12 — Performance baseline = MEDIUM at 60 fps with 8 karts on the owner's Android flagship — replaces the GTX 1650 laptop baseline.
- 2026-12-12 — Touch controls: left floating stick + Fire/Drift/Rear toggle/Look back (owner); layout editor replaces keyboard rebinding.
- 2026-12-12 — Android APK built from M1 onward (brief had exports at M6) — the owner needs to feel driving on the phone early.
- 2026-12-12 — Godot 4.7.2-stable — latest 4.7 maintenance release on 2026-12-12.
- 2026-12-12 — 2-plate hull default, Glass Hull as lobby option (owner).
- 2026-12-12 — Announcer is text-only callouts — avoids TTS voice-license uncertainty.
- 2026-12-12 — Quaternius skipped — host unreachable from the dev container; Kenney + Poly Haven + ambientCG cover needs.
- 2026-12-12 — Own minimal GDScript test runner instead of GUT — no external addon, fully CLI-driven.
- 2026-12-12 — License check + credits in GDScript, asset fetch in Python — owner can run the check on the laptop without Python; fetching only happens in dev.
- 2026-12-12 — Screenshots rendered in-container with Xvfb + mesa lavapipe — verified Forward+/Mobile render works; FPS from it is not meaningful.
- 2026-12-12 — Tick Charge rear = sticky trap dropped behind; Bait Crate forward = lobbed ahead — brief gave only one use for these; every weapon needs Flip-Fire.
- 2026-12-12 — M3 weapons: Rivet Spitter, Flare Rocket, Mortar Pod, Bulwark Plate, Overdrive Cell, Bait Crate; zone-based ones (Slick Can, Tar Lobber, Magnet Pulse, Tick Charge) in M4 with Surface Shots.
- 2026-12-12 — features.json adds `verify` (auto/manual) and `optional` (stretch modes) fields; `passes` may be "needs_manual_check" — makes manual items explicit.
- 2026-12-12 — Linux headless export added at M6 only to satisfy "exported build runs the LAN test".
- 2026-12-12 — Milestones don't wait for owner manual results; reported results are handled at the start of the next session (tuning loop) — avoids idle sessions.
- 2026-12-12 — Mode rules: Beacon Hold personal 60 s countdowns; Wreck Echo/Crown points in Scrap & Crew Brawl only; lives 0 = unlimited; cap = 8 karts incl. host and bots — filled gaps found by the builder check (SPEC §6).
- 2026-12-12 — Phone perf bar: avg ≥ 58 fps and p99 ≤ 20 ms with the phone hosting 7 bots — "≥ 60 avg" fails under a 60 Hz vsync cap.
- 2026-12-12 — Karts, cranes, containers, floodlight towers built in-house by tools/models/ scripts, ledgered as `original` (owner) — CC0 libraries lack realistic scrap karts/cranes.
- 2026-12-12 — Owner's test phone: OnePlus 15R (high-refresh display) — performance bar set against it; FPS cap offers 30/60/120.
- 2026-12-12 — M0 materials from Poly Haven (asphalt_track, rusty_metal_02) instead of ambientCG — ambientCG zips are served from acg-download.struffelproductions.com, not on the allowlist; fetcher still supports ambientCG once the owner allows that host.
- 2026-12-12 — Kept the sphere ("kart on a ball") controller; seam test passes (0.0000 m jitter) after: floor tiles share ONE static body (one box shape per tile, separate meshes) so Jolt's enhanced internal-edge removal applies; `jolt_physics_3d/collisions/collision_margin_fraction=0` (rounded box edges made V-grooves at joins); grounded karts drop velocity pointing away from the ground. Separate bodies per tile bumped 0.78 m. Raycast-suspension fallback not needed.
- 2026-12-12 — Ground check is a short sphere cast, not a ray — a ray exactly on the shared edge of two floor shapes misses (kart thought it was airborne).
- 2026-12-12 — Grip turns velocity toward the heading keeping its magnitude (arcade); speed caps apply to total horizontal speed — subtracting lateral velocity made drifts bleed 22→8 m/s.
- 2026-12-12 — Boosts start from at least max_speed + tier impulse — drift release must always push past top speed.
- 2026-12-12 — M1 review fixes: physics interpolation on (120 Hz phones render between 60 Hz ticks); ground-stick paused for 0.3 s after knockback; drift retuned (grip 4.0/s, turn 35–100°/s) so slip stays < 35°; boosts don't flip a reversing kart; touch stick 15% deadzone; safe area re-polled every 0.5 s and mapped via window (not screen) size; handling constants moved into kart_tuning.tres.
- 2026-12-13 — Hotspot-first LAN (owner: 'like local Among Us'): discovery socket enables broadcast (Android multicast lock), beacons to every private /24, lobby lists private IPs hotspot-range first; no internet needed.
- 2026-12-13 — M2 review fixes: silence checks skip while catching up after a stall (host hitch dropped all clients); 5 s join grace at match start; ENet timeouts 1–4 s; kicked clients get a reliable explanation; broadcasts only to accepted players; mobile-data interfaces (rmnet/ccmni/…) hidden from the lobby IP list; `--server` alone = real dedicated host (2+ players, 15 s lobby, rounds back to back); bot-takeover lobby toggle + owner_changed event; clients latch Fire for 100 ms against packet loss. LAN scenarios hoststall/clientstall added.
- 2026-12-13 — M3 review fixes: hull timers tick on clients (HUD respawn/shield), round_over set on round_end (nothing scores after the whistle), disabled karts drop their collision layer, revenge counts once per grudge, fresh crate seed per match, shield-ram credit only for the kart driving in, decoy radius from data; clients keep projectiles flying until the displayed time reaches the host's end tick (no rocket vanishing ~4.5 m short). Scoring-rule tests use host hit events by design; HUD test now input-driven.
- 2026-12-13 — M4-13 prediction: NOT adding client-side prediction/reconciliation yet. Reason: Godot/Jolt can't re-simulate one body's physics for input replay, and a partial "local sim + blend" risks rubber-banding on phones; on a hotspot LAN (RTT ~5–20 ms) the own kart's added latency is snapshot interval (≤33 ms) + buffer. Mitigation shipped: own kart uses the 50 ms minimum interpolation buffer (others 100 ms), and Fire is latched against packet loss. Revisit after the owner's M2-18/M3-18 phone LAN report; if driving feels floaty, add local simulation of the own kart with smoothed correction to host state.
- 2026-12-13 — M4 rules: ghosts pass through karts and can't be hit or take crates; Tick Charge passes once per new contact; tar bleeds speed 3x faster than post-boost overspeed; external pushes (Magnet) suspend the idle slope-hold; only mines and bait crates trigger on touch.

## Mobile renderer audit (M5-02, Godot 4.7.2, verified 2026-12-13 by enabling each effect on the Mobile renderer)
| Effect | Mobile renderer | Replacement used |
|---|---|---|
| SSAO | not supported ("only Forward+/Compatibility") | baked AO maps in PBR materials; blob-shadow decals under karts on LOW (no moon shadows). No decals under props (M5 review correction) |
| SSR | not supported | reflection probes over the yard + wet-asphalt shader (darker albedo, low roughness, puddle mask) |
| SSIL | not supported | ambient from the HDRI sky + emissive fixtures + fill omni lights |
| SDFGI | not supported | reflection probe + tuned ambient. LightmapGI cannot be baked: the yard is built in code at runtime (M5 review) — owner decision pending |
| Volumetric fog / light shafts | not supported | depth/height fog + additive light-cone meshes under floodlights + fog-card particles (Fog Bank) |
| Glow / bloom, tonemap (AgX), auto-exposure-ish exposure | supported | used |
| MSAA, render scale (scaling_3d bilinear) | supported | per preset |
| FSR1/FSR2 upscaling | not supported on Mobile ("FSR1 only Forward+") | bilinear render scale + FXAA on LOW |
| Decals, GPU/CPU particles, reflection probes, omni/spot shadows | supported | per preset budgets |
- 2026-12-13 — M4 review fixes: friendly fire off covers rams, Tick Charge and sticky hits (smash() checks the mode); lives rank survivors first (last kart standing wins); beacon drops carry the exact countdown; per-mode score limits (Beacon Hold ignores them); empty weapon list = crates off; strips arm before boosting; a second Tick Charge is kept while one is live; Harbor Shifts start every interval; steals need a point to steal; blackout dims moon/ambient; shifts revert at round end; eliminated players spectate.
- 2026-12-13 — Headless processes skip purely visual dressing/particles (LAN harness CPU hitches at match start); ENet timeouts 3–6 s (ENet's fast retransmit backoff on LAN dropped peers ~1.2 s into a host hitch; in-match drops use the stall-aware app-level checks); screenshots/ and benchmarks/ have .gdignore so they never ship in the APK; container-local release keystore (store releases need the owner's key).

## M6 (2026-12-13)
- Data resources use typed Arrays, not PackedStringArray/PackedColorArray: in Godot 4.7.2 exported builds
  those came back empty (editor fine). Guarded by test_export_presets.
- The Linux server build uses the debug template: the 4.7.2 release template logs a spurious
  "disconnect a nonexistent connection ... tree_exited" engine error at quit. It is a test/host tool, not shipped.
- Bots: level 1 = M3 behaviour (kept as the benchmark opponent), level 2 = default (aim leads, weak
  and near targets, turn-cost goal choice, uses utility pickups at once). Lobby setting "bot_level".
- Screens share a Screen base; only the newest open screen answers Back (Android sends the back
  notification to every node). In a match, Back opens Pause.
- LAN results: the host can take everyone back to the lobby (Net.end_match); late joiners can then join.
- Owner decisions after play-testing 0.7.x (2026-12-13): keep the Scrap Pistol (default on, lobby
  toggle; 3 rivets = 1 plate); crates respawn after 5 s instead of ~10 s. M3-01's acceptance text
  still says "~10 s" (only the owner edits acceptance text); its evidence records the change.

## 0.8 car roster (2026-12-13, owner request)
- Owner asked for real cars (Koenigsegg, Bugatti, Lamborghini, F1, Pagani, McLaren) + a "DaBaby car"
  meme. No licensed 3D models were reachable (no model sites on the allowed hosts), and brand names,
  logos and a real person's name/likeness aren't ours to use. Per the owner's fallback, all cars are
  our own designs in each class's style (tools/models/build_cars.gd), with fictional names
  (Nordvind, Monarque, Fulmine, Apex F, Vento Arte, Albion), no badges; the meme car is a cartoon
  "Let's Go Convertible" with an original synthesized shout, replaceable by the player's own file.
- Looks only: every car rides the kart's physics ball (same hitbox/handling; test_cars proves equal paths).
- Bug found: glTF export never named materials, so since M5 the "paint"/"taillight"/"steel" surface
  overrides (garage paint, crew colours, container paint) never applied in game. Materials are now
  named in MeshBuilder; all models rebuilt; test_cars checks the paint material really is on the body.
- Blackout forces every headlight on (MEDIUM hides rival headlights for the 8-spot-light budget).


## 2026-12-14 — Bigger yard, slower karts, 12 s crates (owner play-test)
Owner asked for lower speed, bigger/wider maps and a 12 s crate respawn. The yard is 104 m (was 80);
every hand-placed layout point scales by `layout_scale()` so cover, spawns, lap and crates stay in
proportion, and containers keep real-world size. max_speed 19 m/s (was 22). 12 crate spots (was 8).
M3-01's "~10 s" acceptance text is superseded by this decision (features.json evidence notes it).

## 2026-12-14 — Race mode R1 (0.12.0)
Owner: skip Unity; next major update = a race mode where you shoot while racing, as realistic as a phone
allows. Owner picked a Cup of circuits (each race on one themed track) and respawn-at-checkpoint.
- Tracks are data (TrackDef: control points, width, laps...) built by RaceTrack, a GreyboxArena
  subclass made of the same named parts the themes dress, so all 10 maps are race venues for free.
- Host-authoritative race state via events (race_count/go/lap/finish/pos); clients never compute laps.
- Balance from measured 7-bot races (docs/research/race_mode.md): weapons held 3 s after GO, pistol 9
  rivets per plate in races, bots use crate items within 5 s. No speed rubber-banding.
- The galactic/neon/sakura wall trims now follow each barrier box's transform and merge per body
  (they assumed one box per wall body). test_maps reads the neon material from the merged mesh.

## 2026-12-14 — Riot Cup (0.12.1)
- Cup = data (CupDef: tracks + venues). Points live in match settings ("cup_round", "cup_points" by
  driver name) so the host's Next race carries them to every client with the normal match start.
- Found by the new LAN cup test: Rematch/Next race starts the next match at once, and a client's last
  input from the old match (high seq) reached the new match first, so every new frame failed the seq
  check and the client was dropped as silent after the join grace. Inputs now carry the match id
  (settings seed); the host ignores frames from another match. Applies to brawl rematches too.
- CupDef uses Array[String], not PackedStringArray (empty in exported builds, test_export_presets).
- New tracks use the same centreline maths; layouts checked by a script for lap length, tightest bend
  (> 7 m on 2 m samples) and clearance between road sections (test_race_cup asserts the same).

## 2026-12-14 — Race guns by rarity (0.12.2, owner request)
- Owner: crates drop common pistol / rare assault rifle / epic shotgun / legendary sniper / mythic
  rocket launcher; first to reach a crate gets it; minimap: rivals white, player green.
- Drop rates chosen: 40 / 27 / 18 / 10 / 5 %. Guns are race-only (ModeDef.crate_pool); "all weapons"
  and the lobby's toggles never include them, so brawls are unchanged.
- Guns reuse the turret (cadence buffer, full auto, aim assist, spread) with their own ammo; damage is
  a share of a plate, so it means the same with the race's 9 chips per plate and the brawl's 5.
- Race crates come in pairs (was rows of 3) so a row is contested. Race minimap crates turn gold so
  they never look like the green player dot.
- Rarity colours live in Rarity.COLORS (no dependencies: the theme tool reads it) and reach the HUD
  through theme label styles PopupGun*/HudGun*, not overrides (one theme).

## 2026-12-14 — In-app updater via GitHub Releases (0.12.3, owner request)
- Builds are published as GitHub Releases of the (public) repo: the phone reads them with no token.
  Every build from now on: docs/release_notes/<version>.md + scripts/publish_release.sh.
- The game checks releases/latest (on launch on Android, once per run, switchable; and Settings >
  Updates), downloads the APK to user:// and opens it with OS.shell_open: Godot's Android template
  shares app files through its FileProvider, so Android's package installer opens. The APK declares
  REQUEST_INSTALL_PACKAGES (custom permission) so Android can offer "allow installs from this app".
- No silent install is possible for a sideloaded app; the player confirms each update.
- The release key lives only in the build container; its fingerprint is pinned and the publish script
  refuses another key. The owner keeps a backup (docs/UPDATES.md). Obtainium is a documented
  alternative that reads the same releases.

## 2026-12-15 — Realism overhaul → 1.0.0 (owner: "the official version", AAA bar where the phone allows)
- Plan and honest ceiling in docs/plans/realism_overhaul.md: no Lumen/Nanite on phones; the reachable
  bar is the top mobile tier. Each stage shipped as 0.14.x with a plain "how close to AAA" note.
- Cars stay code-built (owner chose in-house models): lathed tyres/alloys/discs, cockpits, glass,
  projector lamps, flake paint; 12k-triangle cap per car kept (test_cars) by trimming segments.
- Guns: CC0 Poly Haven scans (pistol, rifle, ammo can) baked to phone size; per-gun presentation in
  GunLook data. Tracers travel; impacts land on arrival (holes at once, so the old timing test holds).
- Scanned-model textures import at 1K on the phone (2K sources kept): the APK must stay under the
  400 MB the builds are delivered through (442 → 210 MB); no visible change at phone size.
- Forward+ effects (SSR/SSAO/SSIL/volumetric fog/SDFGI) ship only in a separate "Cinematic" test app
  (feature tag, own package) until the owner's phone benchmark shows they hold the frame rate.
- Baked lighting (LightmapGI, stage 6) moved after 1.0: baking 13 venues on the container's software
  renderer is slow and failure-prone, and the owner wanted 1.0 the same day.

## 2026-12-15 — Render budget per circuit (1.0.7)
- Draw calls can't be counted headless, so tests use RenderBudget: a static, unculled estimate
  (surfaces + multimesh surfaces + emitters, LOD0 triangles). Budgets on MEDIUM: venue ≤ 230 draws and
  ≤ 280k triangles, a car with its turret and gun ≤ 32 draws, the turret ≤ 6. Real frame numbers come
  from the benchmark (now with --track=) on lavapipe; FPS only from the phone.
- Cars are about half the draw calls in a race; the merged turret mount (one shared mesh) saved 6 per car.
- Floor stays in 7×7 chunks: the Mobile renderer's per-mesh light limit needs the split near lamps.
- ThemeKit.compose makes one surface per material instance: create shared materials outside loops.

## 2026-12-16 — Aim assist for phone thumbs
- Lock = lowest score inside a wider cone (20°): angle off your line in 12° units plus a little for
  distance, so the car on your crosshair line beats a nearer car off to the side.
- Sticky, host-side, once per tick (CombatSystem.track_assist, before fire checks): a rival must score
  0.3 better to take a held lock; a lock whose rival slips out of the cone lingers to 28° for 0.6 s.
  Clients track their own lock the same way only for the crosshair; the host's lock alone moves shots.
- Walls break a lock at once; cones and lead are capped below 90° so forward fire never helps behind.
- Rockets lead by the exact intercept time from the muzzle (the old one-step lead missed cars turning
  away by ~4°). Hitscan still aims from the kart, matching each gun's own cone check.
- aim_assist_deg stays 12° (bots' race fire tolerance reads it); the new numbers live in ModeDef.

## 2026-12-16 — Photo mode (post-1.0)
- Offline only: Pause > Photo exists in Practice, Time Trial and races/cups vs bots, never in a LAN
  match (host or client). The host simulation can't wait for one player, and freezing only the local
  view of a live match would leave the player's car driving blind. Hud.can_open_photo() refuses
  photo mode whenever Net.state isn't OFFLINE.
- Photo mode keeps the Pause menu's get_tree().paused; Exit always resumes (it is only reachable from
  that menu, opened from a running match). The chase camera is never touched: a separate orbit
  Camera3D (55° lens) becomes current and the old one is made current again on Exit.
- Orbit: pitch 4°..80° above the horizon, distance 2.5..14 m; walls pull the lens in and a ground
  ray keeps it 0.4 m above the floor under it.
- Depth of field: CameraAttributesPractical near+far blur around the orbit distance. It works on the
  Mobile renderer, but with MSAA on (every preset from MEDIUM up) the Mobile DoF pass blurs the
  whole frame (checked on lavapipe with a bare scene: MSAA 2x = all blurred, MSAA off = correct).
  So while DoF is on, photo mode turns MSAA off and FXAA on, and restores the player's settings
  when DoF goes off or on Exit. Exposure = exposure_multiplier, slider in stops (-2..+2 EV).
- Capture: the viewport after the overlay is hidden for one drawn frame, saved as
  user://photos/torque_riot_<yyyymmdd_hhmmss_ms>.png. Headless runs have no renderer to read back,
  so there the save path writes a blank frame (tests); real pixels are checked by
  scripts/screenshot.sh photo_mode.
- Public Pictures folder (Android): no new permission. Android 11+ lets an app create its own files
  in shared Pictures/ through the file path without any storage permission, so the capture is also
  written to Pictures/TorqueRiot/ when that write succeeds; on Android 7–10 it needs
  WRITE_EXTERNAL_STORAGE, the write fails, and the photo stays only in user:// (the toast shows
  where it went). Not yet verified on the owner's phone.

## 2026-12-16 — Heat guard: thermal-aware frame cap (post-1.0)
- Source: PowerManager.getCurrentThermalStatus() (API 29+) through AndroidRuntime/JNI, read every
  3 s (data/thermal_rules.tres poll_s) from GraphicsSettings._process, never per frame. Any missing
  piece (not Android, no activity, API < 29: no such Java method) reads -1 = UNAVAILABLE = no-op.
  getThermalHeadroom (API 30) is not used: the status levels are enough for a cap and are what the
  OEM's own throttling follows; headroom forecasts vary a lot between vendors.
- Rule (ThermalGuard.effective_cap, pure): NONE/LIGHT = the player's cap; MODERATE = at most 90, or
  the fastest panel mode in 60..90 (a 60/120 panel gets 60; unknown panel 90); SEVERE and hotter =
  60. A lower chosen cap (30, 60) is always kept; Max (0) counts as above every limit.
- SEVERE also turns adaptive resolution on (down to the preset's adaptive_min_scale) even on presets
  without it; once the guard lets go, the preset's render scale comes back.
- Hysteresis: a hotter reading applies at once; a cooler one only after readings have stayed below
  the applied level for cooldown_s (20 s), counted from the first cooler reading; a hotter reading
  in between restarts it. Then it steps to the current reading (SEVERE -> MODERATE -> NONE can take
  two cool-downs).
- The player's choice is never written: GraphicsSettings.current.fps_cap / overrides stay as chosen;
  only Engine.max_fps and DisplayRate.request get the effective cap (refresh_frame_cap).
- Switch: Prefs access.heat_guard (default on), Settings > Graphics "Heat guard". Off = chosen cap.
- Feedback: FPS counter "… · heat: limited to N" while limiting; one kill-feed line per match
  ("Phone is hot — frame rate limited to N") via Hud.feed, also when a match starts already hot.

## 2026-12-16 — Daily Challenge (post-1.0, offline)
- Seed: the local calendar date "YYYY-MM-DD" (Time.get_date_string_from_system(false)), hashed with
  32-bit FNV-1a (+ data/daily_challenge.tres seed_salt) into a RandomNumberGenerator; integer draws
  only (randi_range), in a fixed order: circuit, car, weather, bot difficulty, laps. Same date = same
  challenge on every device; no network, no server clock. Local date on purpose: a "day" is the
  player's day, so two phones in different time zones may be on different days for a few hours.
- Pool: every Cup circuit once (16), raced on the venue its Cup uses; cars from the whole roster;
  weathers / difficulties / lap range (2..4) / rival count (5) from DailyRules.
- Gold = laps x circuit centreline length / gold_speed + gold_start_s (18.5 m/s, 2 s): about a Hard
  bot's pace (a Hard bot ran 1 lap of Dune Sprint from the grid in 34.6 s; gold for that is 36.7 s).
- Saved in Prefs profile "daily" (user://settings.cfg, beside the stats): {"best": {date: s},
  "streak", "last"}; last 31 days of bests kept. Streak: finishing the day after "last" adds one, the
  same day changes nothing, a gap restarts at 1; the card shows 0 once a whole day was missed. A clock
  set backwards never moves the streak. Only a finish counts (DNF records nothing).
- The challenge car is passed in this race's look only; the saved garage car is never written.
  Rematch reruns the same date's challenge (even after midnight); Menu forgets it.
- Main menu: Daily Challenge sits in the action grid; Quit moved to the free cell beside the last
  picker so the menu still fits a 720p-high screen without scrolling.

## 2026-12-16 — APK size pass (220 -> 156 MB, docs/APK_SIZE.md)
- Sky panoramas stay 2048x1024 but import VRAM-compressed with HDR compression: ASTC 4x4 HDR on Android
  (BC6H on desktop), 2.1 MB instead of 8.4 MB of RGBE9995 each. GPUs without ASTC HDR get Godot's
  load-time decode to RGBA half (renders the same; 16 MB of VRAM for the one sky in use).
- Low-frequency maps at 512 px: scanned props' AO/roughness/metal (`_arm_`/`_rough_`) and the themed
  venues' terrain roughness. Hero exceptions keep 1K: the guns and ammo box (on the car, next to the
  camera), the harbor asphalt (wet floor) and rusty_metal_02 (car paint detail).
- Normal and albedo maps keep 1K; LDR textures stay ETC2 (Godot's ASTC is 4x4 = 8 bpp, double ETC2 RGB).
- Budget in data/apk_budget.tres (APK <= 165 MB, shipped imports <= 135 MB), enforced by
  test_apk_budget from the presets and .import files; tools/fix_texture_imports.py writes the limits.

## 2026-12-16 — Tilt steering (Settings > Controls > Steering: Stick / Tilt)
- Opt-in; Stick stays the default. Prefs access.steering ("stick"/"tilt"), access.tilt_sensitivity,
  access.tilt_neutral (in "access" so "Reset touch layout" does not reset it). Tuning in
  data/tilt_tuning.tres (dead zone 3°, full lock 25° at sensitivity 1, smoothing 0.05 s, slider 0.5-2).
- TiltSteer (src/input/tilt_steer.gd) is sampled by LocalInput once per 60 Hz tick while it builds
  the InputFrame: no protocol change, gameplay still reads only InputFrames. A held key / pad stick
  wins over tilt; bots and remote players never touch it. With Tilt the touch stick only sets
  throttle (auto-gas / pull back to brake), its x is ignored.
- Roll = atan2(-x, |(y, z)|) of the gravity reading (Input.get_gravity(), accelerometer fallback):
  the angle of the screen's x axis to the horizontal, so how far the phone is reclined does not
  matter. Android reports the reaction to gravity, hence -x (sensor_x_sign in the tuning file).
- Both landscapes: Godot's Android layer rotates sensor values into the screen's axes, but only on a
  configuration change, which a 180° landscape flip does not raise; DisplayServer.screen_get_orientation()
  returns the *requested* orientation (always SENSOR_LANDSCAPE here), so it cannot tell the two
  apart. The turned frame is therefore detected from the reading itself (screen-up axis pointing
  down, with hysteresis) and the roll negated; works whether or not Godot caught the flip.
- Android only delivers sensor readings when enabled in project.godot (input_devices/sensors/
  enable_accelerometer, enable_gravity; Godot 4.7 defaults both off). They stay registered while the
  app runs (SENSOR_DELAY_GAME), a small battery cost even with Stick.
- Test seam: TiltSteer.gravity_override (Callable) replaces the sensors.

## 2026-12-17 — Copy phone report (Settings > Graphics)
- Owner diagnostics for phone checks: PhoneReport (src/ui/phone_report.gd) builds a ~11-line plain-text
  report from a snapshot dictionary (pure, tested) and collect() fills it from the live game. Copy
  puts it on the clipboard only (DisplayServer.clipboard_set); nothing is sent anywhere. Show reveals
  the same text in a read-only TextEdit (styled in ui/theme.tres via tools/ui/build_theme.gd).
- Privacy: the device model is the only device-identifying value; no player name, IPs or file paths
  (the Photos line says only "N saved" and whether the last capture reached Pictures).
- Texture support uses RenderingServer.has_os_feature("etc2" / "astc" / "astc_hdr"), the names Godot
  4.7's renderers answer; skies = each res://assets/hdri/*.hdr loads as a Texture2D (on GPUs without
  ASTC HDR Godot decodes at load, so "loaded" with ASTC HDR "no" is the expected fallback).
- Headless has no clipboard: PhoneReport.last_copied holds the last copied text for tests.
  PhotoMode.last_saved_path / last_public_path record the last capture of this run.

## 2026-12-17 — Android frame pacing off (1.0.36, from the owner's phone report)
- OnePlus 15R report on 1.0.35: panel rates 120/60/90/144/165, game asked 165 Hz, display stayed at
  60 Hz, measured 31 fps on LOW. Swappy (frame pacing, mode 0 since 1.0.25) votes its own surface
  frame rate and steps to a 2-vsync interval when frames miss: the 60 Hz lock and the 30 fps halving.
- Frame pacing is now off; Vulkan FIFO still syncs to the display. DisplayRate's vote is the only one,
  plus View.setRequestedFrameRate on Android 15+, re-asked on resume/focus. 1.5 s after asking, the
  counter says when the phone kept a lower rate and points to the phone's own refresh settings
  (ColorOS: Display > Screen refresh rate, and the Games app can cap games).
- Replaces the 1.0.25 test expectation "Swappy mode 0"; owner told in the 1.0.36 summary.

## 2026-12-22 — REDLINE career, economy and the owner's admin page
- Save: user://redline.cfg is JSON (parsing it can never build objects; no engine errors on junk),
  versioned, cleaned field by field on load, written to a temporary file and renamed. An unreadable
  file is kept as .bad and the career starts fresh.
- Economy (data/redline/economy.tres, events.tres): every bonus is a share of the event's prize.
  tests/redline/test_career_economy.gd plays 12 simulated average drivers: second car after about 5
  races, an upgrade at least every 3 races, the first S car after about 75. Change the numbers there
  and that test says what it does to the pace. No real money, timers or ads.
- Rivals: RedlineField.build(rating, count, seed) is pure, so every device gets the same field. An
  event's rivals move half way towards the player's rating, at most 12%, so upgrades always help.
- Owner page: the repository is public and the APK can be unpacked, so neither holds a password or
  the owner key, only the SHA-256 of the key. With 25 random characters nobody can search for the key behind the
  hash; a key made of words would be weaker. Setting up a phone needs the key once; login name + password are then stored on that phone
  as a random 16-byte salt and PBKDF2-HMAC-SHA256 (100,000 rounds, about 0.2 s on a worker thread).
  Compared in constant time; five wrong tries wait 30 s, counted before the check and kept on disk.
  Signed in lasts until Sign out or the app closes.
- What this does not protect against: the check runs on the player's own phone, so someone who changes
  the game's code or edits files on a rooted phone can unlock their own copy. It keeps ordinary players
  out; it cannot protect a shared secret or other people's games (LAN hosts have "Equal cars").
- Owner mode works on its own save (user://redline_owner_save.cfg). The earned career is not read or
  written while signed in, except by "Reset career", so signing out returns exactly what was earned.
- Showroom floor: the Mobile renderer has no screen-space reflections, so the reflection is a second,
  mirrored car lit by mirrored lights on their own layer, blurred in the floor shader. The moving light
  on the paint is Environment.sky_rotation turning a radiance map that is rendered once.

## 2026-12-22 — REDLINE (2.0): APK budget raised by the integrator
- Imported assets 135 -> 165 MB, APK 165 -> 200 MB: the owner's new mode adds eight detailed cars
  (~12 MB) and three circuits (~7 MB) on top of everything kart battle ships. The contract allows
  the mode +45 MB; measured growth is about 20 MB.
## 2026-12-22 — REDLINE LAN picture: own car predicted, others carried forward
- The kart modes show the past (own car 50 ms, others 100 ms). At 100 m/s that is 5 and 10 m, by different
  amounts, so racing side by side would be drawn wrong. In REDLINE every car is shown at the host tick our
  next input will be used in: others carried along their arc from the newest snapshot, ours simulated here.
- No rewind and replay: the host's car is compared with our remembered one after the same input and the
  difference is worked in over a few snapshots. RedlineCar computes its own motion, so host and client agree
  to centimetres and small corrections are enough; replaying would run the whole car up to 15 times a snapshot.
- Client cars don't collide with each other: contact with a car shown at a guessed place would be a guess
  too. A bump arrives as a correction, about one round trip late.
- Snapshots are read on the physics tick, never between ticks: moving a body in between loses a step.
- Kart modes keep their interpolation. data/redline/net.tres `enabled` switches REDLINE back to it.

## 2026-12-22 — Exports lost packed arrays (found before 2.0 shipped)
- Godot 4.7.2 exports `@export var x: Packed*Array = []` as EMPTY, whatever the .tres says. REDLINE's
  circuits had no road in an exported build; kart circuits had lost boost pads and crate rows in every
  phone build since 0.12. Rule: no literal default on packed exports (test_export_presets).
- The export cache (.godot/exported) hides the fix, so scripts/export.sh clears it every time, and
  scripts/check_export_data.sh compares every data array in the finished build with the source.

## 2026-12-22 — 2.0.1: menus
- launch.tscn replaces the title as the first scene; title.tscn (with its live 3D yard) stays in the repo, unused.
- The menu pictures are our own renders: no licence questions, and they show the real game.
- Sounds are built by one worker task behind SoundCache (a mutex round each lookup), not one per frame.
- LOW with a raised render scale now adapts: the owner's report was LOW at 1.00 on a 2800x1272 screen.
- Publishing: the owner chose the release-files branch; the signing key stays in the build container (docs/UPDATES.md).

## 2026-12-22 — 2.0.2: thumbs
- REDLINE's default is two fixed arrows (owner: the floating stick is awkward, "it should be fixed not floating").
  Kart battle keeps its stick: the owner wants the 2.0 updates to be about REDLINE only.
- TouchScroll (one node_added hook) instead of setting mouse filters by hand on every card.
- The display's refresh rate left the FPS counter; Copy phone report still has it.
- Real cars asked for (Jesko, Absolut): the public repo gets original cars inspired by them, own names, no badges.

## 2026-12-23 — 2.0.3: twelve cars
- Tyrfing R and Tyrfing Vmax are the owner's "Jesko and Absolut": own shapes, names and details in that spirit, because
  the repo and the APK are public. No real names or badges anywhere.
- `Super` (tools/blender/redline_super.py): a car is one file of curves and outlines; the base cuts and dresses it.
- New cars take LAN indices 8-19. The garage shows `RedlineCars.showroom()` (class, then price), not the index order.
- Menus no longer prepare every car's engine: 11 voices x 3 layers cost seconds of a phone's CPU.

## 2026-12-23 — 2.0.4: reflections without a reflection pass
- The street in the paint is drawn from a formula (lamps every N metres, lit fronts of a given height), not from the real
  scene: a live reflection probe would draw the world again six times.
- Heat haze behind the exhaust is four times weaker: the chase camera looks through it at the car, which looked melted.

## 2026-12-23 — 2.0.5: arcade games beside the race
- The owner wrote "they should interfere with authentic race mode"; taken as "should not": own page, own classes, and the
  race code only got neutral hooks (finish_place, _place_at_flag, _players_grace).
- Beat the Clock's gates pay the car's own ideal time times a shrinking factor, so slow and fast cars get equally far.
- Speed Trap and Drift Attack rank by points. Rivals still on the road at the end of Speed Trap are credited their average
  for the cameras they have left; players only get what they drove.
- Drift Attack's rivals use RedlineDriver.show_off (0 everywhere else): they slide wherever the car will.
- ENet no longer throttles unreliable packets (NetConstants.THROTTLE_*): our traffic is small and only the newest packet
  matters, so dropping them after a loading pause only made the start jerky.

## 2026-12-23 — 2.0.7: steering for thumbs
- Response first, grip second: quicker steering alone took a third to half of the wall hits away; x1.25 grip the rest.
  More (x1.5) made an all-or-nothing arrow overshoot and hit more walls again.
- No hidden steering assistant: the same physics for thumbs, pads and rivals, so the race stays honest.

## 2026-12-23 — 2.1.0: RIOT with REDLINE's graphics
- One set of builders: RIOT's maps call REDLINE's world and kit code instead of copying it, so both improve together.
- REDLINE's cars are looks only in RIOT: every car keeps the same physics and hit ball, so the brawl stays fair.
- RIOT's own nine cars and all save data stay; the new cars come after them in the list.
- The Redline Cup reuses four layouts in reverse with new names and pads: new corners without new layout bugs.

## 2026-12-23 — 2.1.1: leaving a match
- Buttons that lead on never live inside content that can grow: content scrolls, the button row stays.
- The Back gesture leaves the results offline only. In a LAN match it would end the host's game for everyone by accident.

## 2026-12-24: ACES instead of AgX (owner's graphics brief)
- Both games, one place: `src/gfx/film_tone.gd` + `data/film_tone.tres`. Progress and measurements: GRAPHICS_PROGRESS.md.
- `aces=false` (a preset field, not in Settings) keeps the old AgX look for comparing.
