# Progress log

## 2026-12-12 — Planning session (pre-M0)
- Done: read brief; downloaded Godot 4.7.2 + export templates (Linux/Windows x86_64 only; Android
  templates still needed) into tools/godot and ~/.local/share/godot/export_templates/4.7.2.stable;
  allowed asset hosts (api.polyhaven.com, dl.polyhaven.org, ambientcg.com, kenney.nl) on the env;
  verified Xvfb + lavapipe renders Forward+; owner Q&A (Android only, OnePlus 15R, stick+buttons, in-house models,
  2-plate hull, 1 laptop); wrote SPEC.md, features.json (106 entries), CLAUDE.md, DECISIONS.md,
  MANUAL_TESTS.md, design doc, milestone plan.
- Broken / open: Android SDK host (dl.google.com) not yet allowed; Android export templates not extracted.
- Next: wait for owner "go", then M0 (see docs/plans/milestones.md).
- Resume: `cd /home/user/Torque-Riot && cat claude-progress.md && git log -10 --oneline`

## 2026-12-12 — M0 Scaffold & harness (done, 2 items need owner)
- Done: project.godot (Mobile renderer, Jolt, 60 Hz pinned, ETC2/ASTC, sensor-landscape=4); scripts/init.sh
  (idempotent Godot + templates incl. Android); headless runner (tests/run_tests.tscn, --fixed-fps 60, Logger-based
  error capture, per-test timeout, 7 self-test fixtures); GDScript license check + CREDITS generation; Python
  fetcher (Poly Haven HDRI/textures + ambientCG, md5, .part files, atomic ledger); Android export via Ubuntu
  JDK17/apksigner/zipalign (no dl.google.com needed: scripts/setup_android.sh); boot screen; debug APK (37 MB).
- Review: fresh reviewer found 8 issues (orientation 6→4, runner error leaks, license-check holes, fetch
  robustness); all fixed with tests.
- Open: M0-05 passes:false — ambientCG zips come from acg-download.struffelproductions.com (blocked); materials
  came from Poly Haven instead. Owner: allow that host or accept Poly Haven. M0-09 needs_manual_check (APK sent).
- Next: M1 (plan: docs/superpowers/plans/2026-12-12-m1-drivable-kart.md). Draft M1 code is in
  /tmp/claude-0/s/828008043648/scratchpad/m1 (may be gone after restart; plan describes everything).
- Resume: scripts/init.sh && scripts/setup_android.sh && scripts/run_tests.sh

## 2026-12-12/13 — M1 Drivable kart (done) + M2 LAN multiplayer (done, review pending)
- M1: sphere controller (drive/steer/reverse/drift tiers/boost/pads/knockback), chase cam, touch stick +
  buttons, greybox arena, bot driver, 60 s bot lap over ramp + pad. Seam fix: one floor body + zero
  collision margin + ground-stick (DECISIONS.md). Fresh review found 8 issues → all fixed with tests.
- M2: Net autoload (ENet host/join/lobby/refusals: full, version, in-match; graceful bye; app-level
  silent-peer drops), Discovery (beacons, ping, 3 s expiry, hotspot-first IP list, multicast lock),
  MatchSession (host sim, 30 Hz snapshots, client Hermite interpolation 100 ms), LAN harness
  (scripts/run_lan_test.sh --scenario all: basic, dedicated, disconnect, hostquit, full, latejoin),
  placeholder menus (main/host-join/lobby), README + docs/LAN_TROUBLESHOOTING.md. Owner asked for
  hotspot play "like local Among Us" → SPEC §10 note.
- Tests: scripts/run_tests.sh 99/99; LAN all 6 PASS twice. Known flake: once a client measured
  18 snapshots/s during the back-to-back "all" run (3 reruns at 30/s).
- APKs sent: 0.1.0 (M1), 0.2.0 (M2). Manual pending: M0-09, M1-17, M2-18, M2-19. M0-05 blocked on
  ambientCG host (acg-download.struffelproductions.com) or owner accepting Poly Haven materials.
- Next: M2 review fixes (running), then M3 combat (plan docs/superpowers/plans/ — write at start).
- Wake-ups: send_later at 2026-12-13T07:40Z.

## 2026-12-13 — M2 review fixes + M3 Combat core (done, review running)
- M2 review (9 findings) fixed: stall-tolerant silence checks, join grace, kick message, accepted-only
  broadcasts, dedicated host loop, mobile-data iface filter, bot takeover toggle, fire latch. New LAN
  scenarios hoststall/clientstall (mutation-checked).
- M3: CombatSystem (event-sourced: host decides, `emit_event` applies + replicates), 6 weapons with
  Flip-Fire, hulls/smash/respawn/shield, crates (seeded weighted), Scrap Brawl (time/score limit,
  awards), bots that fight, HUD (kill feed, popup, plates, weapon hint, results podium), juice
  (hitstop/shake/duck/haptics/pool), Audio buses, practice = offline MatchSession. LAN `smash` scenario.
- Tests: 138/138; LAN 9/9 scenarios PASS. APK 0.3.0 sent. Manual pending: M0-09, M1-17, M2-18/19, M3-18.
- Next: M3 review fixes, then M4 (plan: docs/superpowers/plans/2026-12-13-m4-signature.md).

## 2026-12-13 — M4 Signature mechanics + modes (done, review running)
- M3 review (9 findings) fixed (client hull timers, round_over, invisible wall, revenge, seed, ram credit,
  deferred client projectile removal, stronger LAN checks).
- M4: Slick Can, Tar Lobber, Magnet Pulse, Tick Charge; Surface Shots (oil/tar/strips, 8 s);
  Wreck Echo ghosts + steal; Bounty Crown (+2, Crown Breaker, minimap); Harbor Shifts (fog/rain/
  crane/blackout, 45 s, 5 s warning, HUD banner, captions); Crew Brawl; Beacon Hold; lives; full lobby
  config UI; LAN crew/beacon scenarios; prediction decision (own kart 50 ms buffer).
- Tests 172/172; LAN 11/11. APK 0.4.0.
- Next: M4 review fixes, then M5 realism (in-house models via tools/models, wet shader, lighting,
  presets, benchmark, art/UI docs).

## 2026-12-13 — M5 Realism pass (done, review next)
- M4 review fixes (11 regression tests). M5: renderer audit, ART/UI docs, GraphicsSettings presets,
  generated models (kart/container/crane/tower), harbor dressing (wet shader, water, cranes, skyline,
  floodlight towers + shafts, fog cards, probe), kart VFX, explosion rings/flashes, synthesized SFX +
  engine + adaptive music, debug overlay, benchmark, preset screenshots, release APK 35 MB.
- Issues fixed on the way: FSR is Forward+-only (bilinear on Mobile); headless dressing hitch broke LAN
  stall tests → dressing skipped headless; ENet timeouts relaxed to 3–6 s.
- Tests 201/201, LAN 11/11. APK 0.5.0. Manual: M5-11/12 + optional LightmapGI bake.
- Next: M5 review, then M6 (theme, all screens, settings incl. touch layout editor + accessibility,
  garage, credits, better bots, Linux server export for LAN test, README, final reviewer).

## 2026-12-13 — M5 review fixes + M6 groundwork
- M5 review (fresh-context, 8 findings) fixed:
  - Own-kart headlight shadows now work (`is_local`).
  - Rival headlights and blob shadows are per-preset.
  - The probe and particle budgets follow the preset.
  - Camera rain and speed lines added (CameraFx).
  - Light shafts were upside down; fixed.
  - Proximity fade removed (it forces a depth copy on Mobile).
  - Low-poly particles and aviation lights; moon uses 2 shadow cascades; height fog added.
  - Benchmark: `--preset low` form works, custom overrides are set aside, wall-clock frame times, Back button.
  - Overlay shows measured frame time; noise textures sampled with mipmaps.
  - Regression tests: tests/integration/test_m5_review.gd (9).
- M5-06 is back to passes:false: the yard is built at runtime, so a LightmapGI editor bake is impossible.
- M6 groundwork:
  - Prefs autoload (audio/touch/access/profile in user://settings.cfg).
  - OFL fonts fetched and ledgered.
  - Touch layout (offset/scale/opacity/left-handed, edit mode); drift hold/toggle.
  - Shake/flash scaling; colorblind team palettes; crew names no longer name colours.
  - Garage looks (paint/decal/horn) sent over LAN (protocol tr-net-2); smash plays the smasher's horn.
- Tests 210/210, LAN 11/11.

### Owner decisions (open)
- Lightmap (M5-06): accept probe + ambient lighting (no bake), or I build a "save yard as a static
  scene with lightmap UVs" tool that you bake once in the editor on the laptop.

## 2026-12-13 — M6 Polish & ship (done; final review next)
- Theme `ui/theme.tres` (tools/ui/build_theme.gd): chamfered plates, Saira Stencil + Barlow (OFL),
  no per-control overrides.
- Screens on a Screen base (safe area, Back/Android back, 200 ms slide+fade, focus chain, UI
  sounds): title, menu, host/join, lobby, garage (turntable preview), settings (4 tabs +
  benchmark), touch layout editor, credits, pause, results.
- Garage looks are sent over LAN. Accessibility options all work.
- Level-2 bots (lead shots, splash-aware aim, weak/near targets, utility cycling); M3 bots stay as level 1.
- Linux server export runs the full LAN test (11/11 with `--binary`).
- Found: exported builds lose PackedStringArray/PackedColorArray resource values → typed Arrays
  plus a regression test.
- Found: the Linux release template logs a spurious tree_exited error at quit → the server build
  uses the debug template.
- Tests 242/242, LAN 11/11 (source and binary). APK 0.6.0.
- Manual: M6-11 (menus on phone), M5-11/12, earlier items.
- Stretch modes (M6-S1..S4, optional) not done.
- Next: fresh-context final reviewer (M6-12), fix findings.

## 2026-12-13 — M6 final review fixes (0.6.1)
- Reviewer (fresh context) found these; all fixed with tests:
  - The layout editor froze over a paused match.
  - One back gesture closed two screens.
  - The phone keyboard popped up on Garage/Multiplayer entry.
  - A LAN round had no way back to the lobby (new results button + `tolobby` LAN scenario).
  - The HUD ignored the safe area.
  - Added: vibration strength setting; stronger focus test.
- Bot comparison now uses 15 seeds; the M6 bot advantage is real but thin (see M6-07 evidence).
- Tests 248/248; LAN 12/12 from source and from the exported Linux build. APK 0.6.1.
- Open for the owner:
  - M0-05: allow the ambientCG download host, or accept Poly Haven materials.
  - M5-06: no lightmap — accept probe + ambient lighting, or ask me for a bake tool.
  - Manual checks: M0-09, M1-17, M2-18/19, M3-18, M5-11/12, M6-11.
  - M6-12 is flipped by the owner.
- Optional, not done: stretch modes M6-S1..S4; lobby ready/team picker; animated title background.

## 2026-12-13 — Stretch modes (0.6.2)
- Bolt Rush, Last Engine Running, Upgrade Ladder, Tick Tock (M6-S1..S4).
  - New ModeDef fields: lives_default, crates, bolts, ladder, tick restart.
  - Modes can expose bot_goal; bots go for bolts and play hot potato.
- LAN scenarios `bolts` and `ticktock` added; `all` now runs 14.
- Tests 258/258.
- Known flake: during a long `--scenario all` run, `dedicated` once saw 12 snapshots/s.
  It passed 3/3 when rerun alone; the same thing happened once in M5. Watch it.

## 2026-12-13 — SPEC §9 screen gaps (0.6.3)
- Lobby: player cards (paint swatch, name, HOST / READY), client Ready toggle, Crew picker
  (Crew Brawl). Picks carry into the match via settings team_of. Protocol tr-net-3.
- Animated title: the rainy yard in a SubViewport, slow orbit (static with Reduced motion).
- HUD off-screen threat arrows (rivals within 30 m out of view).
- Tests 262/262 (test_spec_screens 4/4). LAN 15/15 (new `crewpick`).

## 2026-12-13 — Owner play-test of 0.6.3 → 0.7.0
- Owner: "fire does nothing, crates give nothing, some crates kill me, driving off, camera bad,
  graphics meh, map dead".
- Rendered probe: pickup and firing do work. Cause: L2 bots dropped Bait Crates (fake crates that
  explode) at once and beat the player to real crates; empty-handed Fire did nothing.
- Fixes:
  - Scrap Pistol: empty-handed Fire shoots a rivet with a 0.9 s cooldown. Lobby option "sidearm",
    on in Practice and new lobbies; off where the setting is absent, so the old M3 test still holds;
    never in Tick Tock.
  - Crates: steel box with a glowing frame plus a green light beam; bait has no beam.
  - Bots keep bait for chasers.
  - Pickup popup; the Fire button shows its weapon; rivet tracers; crates on the minimap.
  - Touch stick auto-gas: full throttle out of the deadzone unless pulled back; softer steer curve.
  - Camera: follows the travel direction (calm in drifts), looks ahead, sits higher/further, swings
    at a separate yaw rate.
  - Yard life: cargo under the cranes, a passing ship, steam vents, amber beacons, a rain/harbor
    ambience loop, colour grading.
  - LAN smash scenario: projectile crate pool (`--weapons`).
  - Fixed: decoy-absorbed rockets reported the decoy centre as their end point (the rare 0.9 m LAN
    sync outlier).
- Kept SPEC values: crate respawn 10 s (asked the owner whether to speed it up).
- Tests 272/272, LAN 15/15.

## 2026-12-13 — Play-through fixes (0.7.1)
- Rendered play-throughs (Xvfb, 2.2:1 phone aspect, screenshots every ~7 s) found:
  - Pistol too strong: the player was smashed 5 s in → it now chips (3 rivets = 1 plate,
    5 s window), with spark + light hit sound per chip.
  - Five of six cover containers and three of four floodlight poles never got their dressing:
    duplicate node names were auto-renamed to @StaticBody3D@N. Fixed with add_child(…, true).
    The yard now shows painted corrugated containers.
  - Every container was tinted rusty orange → paint shows (detail maps kept).
  - Steam vents drew hard squares → soft round puffs.
  - Taillights blew out to white under glow → calmer red.
  - The 3-line weapon hint covered the road → one line for the pistol.
- New: yellow lane lines + crate bay boxes painted on the floor, hazard stripes along the walls,
  steel ramps (each one draw call).
- Tests 273/273. LAN 15/15 except one `dedicated` first-second snapshot ramp ([16,21,24,29,30])
  in the long back-to-back run → cause: match started while clientB was still loading on 4 cores; the dedicated test host now waits 3 s in the lobby (real ones wait 15 s). 3/3 at 30/s.
- 0.7.2: "How to play" card (5 tips) before the first two Practice matches (pauses until
  "Let's go"), also in the Pause menu. Prefs profile.howto_seen. Tests 274/274.
- 0.7.3: owner decisions — keep the Scrap Pistol; crates respawn after 5 s (SPEC, DECISIONS, test_crates, M3-01 evidence updated). Tests 274/274.
- 0.7.4 (owner request): crosshair + aim assist.
  - Aim assist: host-side lobby option "aim_assist" (default on, Practice on). Human-owned karts
    only (bots already aim). Shots bend toward the nearest visible rival within 12° / 45 m; rockets
    and Tick Charge lead the target; mortar shell line turns.
  - Crosshair: HUD reticle 18 m ahead that jumps to the assist target with orange lock brackets.
    Settings > Accessibility "Crosshair" toggle.
  - cone_target skips teammates.
  - Tests 280/280 (test_aim_assist 6/6), LAN 15/15.

## 2026-12-13 — 0.8.0 car roster
- 8 cars, chosen in the Garage, synced over LAN (protocol tr-net-4), random for bots:
  Scrap Kart + Nordvind / Monarque / Fulmine / Apex F / Vento Arte / Albion (own designs in famous
  classes' style, fictional names, no badges) + Let's Go Convertible (meme; original synthesized
  "Let's go!" on smash/respawn; the player can pick their own .ogg/.mp3/.wav in the Garage).
- Same hitbox and handling for every car (test_cars).
- Fixed: material names were lost in glTF export (paint/crew colours/containers never applied).
- Blackout turns all headlights on.
- Tests 286/286.

## 2026-12-13 — 0.8.1 (owner list, part 1: gameplay)
- No driving while wrecked: Wreck Echo is now a lobby option "wreck_echo". New lobbies and Practice
  set it off; an absent setting keeps it on, so the M4 tests still apply. A destroyed car is disabled
  until respawn and explodes: flash, ring, boom, and a charred burning wreck where it died.
- Bullets fly straight: pistol / Rivet Spitter emit a replicated "shot" line (muzzle → hit or range).
- Scrap Pistol: 6-round magazine, 0.3 s between rounds, 1.8 s reload. Every peer counts from "fired";
  the HUD shows "5 / 6" or "RELOADING".
- Health bar (plates + mirrored pistol chips) and shield bar.
- Shield pickups every 12 s (max 2, cyan token + beam, on the minimap). A pickup fills the shield bar,
  which soaks one hit or 3 rivets. L2 bots fetch nearby shields.
- Body roll / squat / dive (visual weight transfer).
- Tests 294/294, LAN 15/15.
- Next: 5 themed maps (Jungle, Winter, Underwater bubble, Galactic, Desert), then an Ultra performance pass.

## 2026-12-13 — 0.8.2 (maps, part 1: map system + The Jungle)
- Map system: MapTheme resource (data/maps/<id>.tres) + ThemeKit + src/arena/themes/<id>.gd. Every map
  keeps the same collision layout (fair, bots/net unchanged); theme sets sky, sun, fog, floor, grip,
  which arena shifts happen, weather look and ambience. Lobby Map picker; Practice map on main menu;
  `--map=<id>` for screenshots/tests.
- The Jungle: Poly Haven rainforest HDRI + forest-leaves floor + mossy rock walls; containers → stone
  ruins with vines; corner poles → kapok trees; 2-row rainforest wall, ferns, light shafts; macaws,
  toucans, a swinging monkey, a jaguar prowling outside; tropical downpour; synthesized jungle ambience.
- Tests 298/298, LAN 15/15.
- Next: Winter Zone, Underwater bubble, Galactic, Desert (a build each), then the Ultra performance pass.

## 2026-12-13 — 0.8.3 (maps, part 2: Winter Zone)
- Winter Zone: frozen-lake HDRI, packed-snow floor with clear ice sheets, snow walls, cover = stacked
  ice blocks with snow caps, snow-loaded spruces (corners + 2-row forest), drifts, always-on snowfall;
  the weather shift is a BLIZZARD (dense sideways snow), falling hazard = ICICLE DROP. Ice grip 0.8:
  test drives the same input on harbor vs winter and the winter car slides wider. Snowy owls, an
  arctic fox, grazing reindeer. Synth wind ambience.
- Shift names come from the map (MapTheme.shift_label / shift_title) instead of always "HARBOR SHIFT".
- Fix: map pickers listed unbuilt maps (showed as duplicate "Harbor"); MAPS now = built maps only.
- LAN beacon scenario now runs on Winter; all 3 peers load it. Tests 301/301, LAN 15/15.

## 2026-12-13 — 0.8.4 (maps, part 3: Underwater Ground)
- Underwater Ground: arena on a reef inside a giant air bubble (soap-film shader: swirling bands,
  bright rim, wobble; foam seam at the sea floor). Deep-sea sky shader (rippling surface glow + god
  rays), floor caustics shader, coral-sand floor, reef-rock walls; cover = brain-coral heads with
  glowing anemones; corners = staghorn coral spires. Outside: swaying kelp (vertex shader), reef
  mounds, 3 fish schools, 2 sharks, a manta ray, a sea turtle, rising bubble columns. Weather shift =
  BUBBLE LEAK, hazard = SUNKEN CARGO. Synth ocean ambience.
- Tests 302/302 (sharks stay outside the bubble; bubble covers the corners), LAN 15/15.

## 2026-12-13 — 0.8.5 (maps, part 4: Galactic Arena + sky fix)
- Galactic Arena: moon-base ring under deep space. Space sky shader (twinkling stars, milky-way band,
  purple/teal nebulae, banded ringed gas giant + moon lit by the sun), regolith floor, armoured
  barriers with cyan strips, glowing crystal clusters for cover, energy pylons with pulsing cores and
  lights, craters and boulders, a turning asteroid belt, spinning ring station, satellite, comet.
  Shifts: METEOR SHOWER, NEBULA CLOUD, SATELLITE CRASH, ECLIPSE (dims the sun). Space-drone ambience.
- Fix: Godot fogs the sky fully by default, so the Jungle/Winter HDRI skies were hidden behind fog
  colour in 0.8.2–0.8.4. MapTheme.fog_sky_affect (default 0.3); test asserts each map's sky shows.
- Maps can rename fog/blackout shifts too (JUNGLE MIST, WHITEOUT, SILT CLOUD, NEBULA CLOUD, ECLIPSE).
- Known (phone check): on lavapipe one Galactic floor tile renders brighter, likely the Mobile
  renderer's per-mesh light limit with 8 headlights + pylon lights. Confirm on the phone.
- Tests 304/304, LAN 15/15.

## 2026-12-13 — 0.8.6 (maps, part 5: Desert Arena — all 5 maps done)
- Desert Arena: goegap HDRI, sand floor, cracked sandstone walls; cover = layered sandstone hoodoos
  (a lizard doing push-ups on one); corners = giant saguaros; dunes, cacti, horizon mesas; sand always
  drifting low; tumbleweeds rolling, vultures soaring, a camel caravan. SANDSTORM shift = blown sand +
  5x haze (MapTheme.weather_fog_mult; blizzard gets 3x). Heat haze / rockfall names. Wind ambience.
- Fix: ThemeKit.ring used a circular radius, so on the diagonals trees/rocks/cacti stood INSIDE the
  square yard (cars drove through them); now a square clearance (ThemeKit.outside). Dunes/craters
  pushed out by their own size; jaguar/fox/tumbleweed circles clear the corners. Tests for both.
- Tests 308/308, LAN 15/15.

## 2026-12-13 — 0.8.7 HOTFIX (owner's 0.8.1 phone play test)
- 120 fps: HIGH preset caps at 120, ULTRA = 0 (no engine cap; vsync + Android frame pacing/Swappy
  match the panel), Settings "Max (display)" option; frame pacing set explicitly in project.godot.
  Physics interpolation was already on, so 120 Hz rendering is smooth at 60 Hz sim.
- Full auto: WeaponDef.automatic (Scrap Pistol): holding Fire keeps shooting at its cadence.
- Misfires, causes found: (1) a press during the pistol's 0.3 s cooldown was dropped (edge-only), so the
  player had to release and press again → now buffered for ModeDef.fire_buffer_time (0.3 s), pistol only
  (crate items still need a fresh press, so a buffered press can't spend one); (2) a tap shorter than one
  60 Hz input sample was never seen → TouchControls._fire_tapped latch; (3) the button hit area was
  only 4 px larger than the button → 16 dp grace, nearest button wins.
- Crate items: all 10 fire from the touch button (test). The Bulwark Plate shield had NO visual → glowing
  bubble (and a rear plate for rear use; the spawn shield shows it too). Every item now shows a use
  callout saying what it did (WeaponDef.use_callout: ROCKET AWAY!, SHIELD UP! RAM TO SMASH, ...).
- Tests 314/314, LAN 15/15.

## 2026-12-13 — 0.8.8 (new app icon)
- Adaptive Android icon rendered from the game's own scrap kart (hot-orange paint, mid-drift, sparks,
  tyre smoke) by tools/icon/render_icon.gd (Xvfb), composed by tools/icon/compose_icon.py: electric-blue
  radial background with speed streaks, bold yellow outline from a car-only pass (reads at 48 px),
  monochrome layer for themed icons, 192 px legacy icon. Wired in export_presets (launcher_icons/*),
  project icon, ledger (original). Verified the APK's mipmaps carry the new layers. Test test_app_icon.
- Tests 315/315.

## 2026-12-13 — 0.8.9 (Ultra performance pass, part 1)
- Benchmark: --map=<id>, records objects/primitives per frame and the map; also writes
  user://benchmarks/<map>_<preset>.json. Lavapipe ULTRA, 8 karts (draws / objects / primitives):
  before: harbor 269/482/160k, jungle 166/379/296k, winter 167/352/335k, underwater 167/380/267k,
  galactic 169/357/90k, desert 145/329/178k.
- Scenery MultiMeshes (forests, kelp, dunes, rocks, asteroids...) no longer cast shadows → primitives
  jungle 114k, winter 128k, underwater 127k, galactic 62k, desert 75k (−55..65%).
- Adaptive resolution (MEDIUM/HIGH/ULTRA): every 0.5 s the viewport's measured GPU time vs the frame
  budget of the target rate (cap, or display refresh when uncapped): > 90% → scale −0.05, < 65% →
  +0.025, clamped [adaptive_min_scale, preset render_scale]. No GPU timing → no-op. Pure step rule tested.
- Tests 320/320.

## 2026-12-13 — 0.9.0 (realism FX + green-screen fix)
- Skid marks: tyres lay marks while drifting or sliding > 3.5 m/s sideways; one MultiMesh ring buffer
  (600 marks, use_colors, older half faded) = 1 draw call. (Basis.scaled scales in world axes:
  use basis * Basis.from_scale for local scale.)
- Damage smoke: a car missing armour (plates below the mode's max) trails dark engine smoke until a
  respawn repairs it.
- Shield bubble: rim-only shader (src/shaders/shield.gdshader), front faces, so it never washes the view.
- Fix: a crate's light beam crossing the camera's near plane washed big screen areas green (seen at
  spawn on a crate) → beam distance-fades inside 1–5 m of the camera. Test asserts the fade.
- Practice scene args for A/B renders: --seed=N, --gfx=field:value[,..] (GraphicsSettings overrides).
- Known, renderer-only (lavapipe): dark screen-aligned blocks (half-screen boundaries, change every
  frame while the scene is still) = llvmpipe tiling artifact, not game geometry. Confirm on phone.
- Tests 322/322.

## 2026-12-13 — 0.9.1 (reviewer fixes + Random map)
- Fresh-context review of 0.8.7–0.9.0 found 3 confirmed bugs, all fixed with tests:
  (1) using a crate item with a normal press (>= 2 ticks) also fired the pistol the next tick (auto
  fire rolled on) → full auto only from a press that started on the pistol (_auto_armed);
  (2) the client fire latch stretched every release by 6 ticks → extra full-auto shot on ~1/3 of holds
  → MatchSession.apply_fire_latch tops presses up to FIRE_LATCH_TICKS in total only;
  (3) adaptive resolution clamped a lower Settings render scale UP to its floor → floor = min(floor, chosen).
  Also: stale Fire tap cleared when touch controls hide; damage smoke uses hull.max_plates; skid guard
  for zero ground direction; adaptive stats reset on apply.
- Random map choice in lobby/practice pickers: GreyboxArena.resolve_map("random", seed), same on
  every peer (shared match seed). Screenshots of all maps committed.
- Tests 326/326, LAN 15/15.

## 2026-12-13 — 0.9.2 (hit marker)
- Crosshair hit marker for the local player's hits: white X on a pistol chip, bigger orange X when a
  plate breaks, fading over 0.25 s, with a UI tick. Test in test_aim_assist.
- Tests 327/327.

## 2026-12-13 — 0.9.3 (new round, step 1: soak + optimization)
- Owner's new round (via session_0112WPKCxE3QNNupwUTws9EA): (1) optimize + bug-fix pass from full
  matches, (2) more maps, (3) roof-mounted turret gun with realistic mechanics, LAN-synced, same hitbox;
  push toward hyper-real look without costing frame rate. Told the owner plainly: GTA-6 look is not
  reachable on a phone renderer; mobile-feasible techniques listed.
- tools/soak/soak.tscn: full match headless at full speed, dressing forced on, per map. Reports events,
  stuck/out-of-bounds/fallen karts, wall-clock ms per tick, hitches > 12 ms with their time.
  `$GODOT --headless --path . --fixed-fps 60 res://tools/soak/soak.tscn -- --map=<id> --autodrive`
  All 6 maps: full 3-min match, ~30 smashes, ~150 crate pickups, ~370 shots, 0 stuck, 0 out of
  bounds, 0 fallen, 0 script errors. CPU per tick 1.3–1.5 ms avg, p99 ~2.5 ms (container).
  NOTE: Performance TIME_PHYSICS_PROCESS/TIME_PROCESS read garbage in headless fixed-fps runs.
- Found: mid-match hitches of 40–45 ms on the first smash/respawn = sounds synthesised on first use
  ("Let's go!" 38 ms, horns 7–9 ms; ~2.5x on a phone). Audio.warm_sfx() builds every clip during the
  menus, one per frame. Mid-match hitches: gone.
- Tests 328/328.

## 2026-12-13 — 0.9.4 (GPU pass: floor)
- Floor visuals: 100 one-metre-thick tile boxes (each also in the shadow pass) → 25 flat PlaneMesh
  chunks of 2x2 tiles, no shadow casting. Collision unchanged (one box per tile, seam test passes).
  Lavapipe ULTRA draws: harbor 267→197, jungle 162→126, winter 163→128, underwater 165→130,
  galactic 167→115, desert 140→121.
- Tests 330/330, LAN 15/15.

## 2026-12-13 — 0.9.5 (step 2: new map Volcano Core)
- Volcano Core: procedural volcanic sky shader (src/shaders/volcano_sky.gdshader: charcoal smoke, red
  under-glow at the horizon, dim sun), burned-ground floor with faint glowing veins, dark-rock walls,
  cover = basalt columns with glowing seams, corners = steaming vents, lava moat (src/shaders/lava.gdshader,
  flowing world-space noise) outside the corners, volcano on the horizon with lava rivers, crater glow
  and smoke plume, lava bombs arcing out, ash always falling, embers off the moat. Shifts: ASHFALL
  (fog x3.5), SULFUR CLOUD, LAVA BOMB. Synth rumble ambience. Soak: clean full match.
- Fetched (Poly Haven, ledgered): approaching_storm (unused: too pastoral), modern_buildings_night,
  burned_ground_01, dark_rock_02, asphalt_02, concrete_block_wall (Neon City next).
- Tests 331/331.

## 2026-12-13 — 0.9.6 (step 2: new map Neon City + transform fix)
- Neon City: skyscraper rooftop at night in the rain (modern_buildings_night HDRI, glossy asphalt_02
  roof, concrete parapets with neon strips), cover = AC units with spinning fans, corners = antenna
  masts with blinking aircraft lights, skyline MultiMesh with a procedural lit-window facade shader
  (src/shaders/tower_windows.gdshader), flickering neon signs, colour-cycling billboards, sweeping
  searchlights, drones. Always drizzling; DOWNPOUR, SMOG, FALLING SIGN, POWER CUT (all neon/windows dim
  via floodlights_changed). Soak clean; ULTRA lavapipe 135 draws / 56k prims.
- Fix: ThemeKit.xf used Basis.scaled (world-axis scale) → rotated non-uniform scenery was sheared and
  every Volcano vein lay along a world axis. Now from_euler * from_scale (local). Test added.
- Tests 333/333.

## 2026-12-13 — 0.9.7 (step 3: roof turret gun)
- Turret (src/kart/turret.gd): visible roof gun on every car (no collision; hitbox unchanged), mounted
  at the body's top. Yaws toward its last shot (and the local player's lock target), barrel recoil
  per round, muzzle flash sprite + light, ejected brass casing, barrel dips while reloading
  (+ "reload" synth clack for the local car). Tracers start at the turret muzzle.
- Realistic spread (host): WeaponDef spread_base/per_shot/max/recover/recover_delay/move, hit_radius.
  CombatSystem.spread_deg = base + bloom + speed penalty; bloom grows per shot, settles 0.35 s after
  the trigger rests. scrap_pistol.fire rolls a seeded deviation: hits if the round passes within
  hit_radius of the rival, else ray-casts on to a wall. "shot" event gained impact kind
  (SHOT_MISS/WALL/KART) → wall sparks+dust or car sparks on every peer.
- Retuned "Pistol Turret": 0.25 s cadence, 10-round magazine, 2.0 s reload, still 3 hits = 1 plate.
- Tests adapted (not weakened): test_081 shot listener takes the impact arg and allows the rested
  spread (owner asked for spread); test_cars skips primitive meshes (turret). New test_turret (5).
- Tests 338/338, LAN 15/15, soak clean.

## 2026-12-13 — 0.9.9 (PC build cancelled)
- Owner cancelled the PC build (via coordinator, 19:34Z): "drop it entirely and revert any PC-only
  work". 0.9.8 (commit 8b2b0b9: Windows Forward+ override, S3TC import, EPIC preset + desktop effects,
  mouse/F11 controls, Windows export preset, PC LAN notes, test_desktop) reverted as a whole; none of
  it helped Android. Version moved forward to 0.9.9 (code 35) so the APK installs over 0.9.8.
- Order restored: optimization/bug fixes → more maps → roof-turret gun polish, Android only.

## 2026-12-13 — 0.10.0 (mobile maxing, part 1)
- Owner (via coordinator 19:34Z): focus fully on mobile; mobile optimization is top priority; push
  graphics/feel as far as a flagship allows while frame rate stays solid.
- BIG: all 52 scanned PBR textures were imported lossless with NO mipmaps (materials are built in code,
  so Godot never auto-detected them as 3D): uncompressed in GPU memory, shimmering and bandwidth-heavy at
  distance. Now VRAM-compressed (ETC2/ASTC) + mipmaps, normal maps flagged. tools/fix_texture_imports.py
  (run after fetching assets; CLAUDE.md updated) + test_texture_imports. APK 92 → 81 MB.
- Every map now has a box-projected ReflectionProbe (UPDATE_ONCE, HIGH/ULTRA via reflection_probes):
  car paint / glossy floors reflect the arena, not just the sky. Test in test_maps.
- Tests 340/340.

## 2026-12-13 — 0.10.1 (mobile maxing, part 2: scaling with the device)
- Ambient particles on the themed maps (snow, ash, sand, city rain, bubbles, embers, plumes) now use
  ThemeKit.particles(n) = n × preset particle_scale (LOW 0.5 … ULTRA 1.25). Test.
- Fake volumetrics that are big additive overdraw layers (jungle LightShafts, underwater Caustics, neon
  Searchlights) join arena._cones → follow the preset's light_cones (off on LOW). Test.
- Tests 342/342, soak clean.

## 2026-12-13 — 0.10.2 (UI update, part 1: Profile + name tags)
- Profile page (src/ui/profile.gd/.tscn, menu "ProfileChip" with avatar + name): name (same pref as the
  Garage), age (0 = don't say, max 99), 12 preset pictures drawn in code (src/ui/avatar_art.gd).
  Prefs profile age/avatar are device-only (Prefs.look() carries neither; test). Theme: AvatarButton.
- Name tags: Juice gives every other car a billboard Label3D with its driver's name (hidden over your own
  car and wrecks). LAN: agent reports kart names; basic scenario checks host + clientB label clientA.
- Tests 348/348, LAN 15/15.

## 2026-12-13 — 0.10.3 (UI update, part 2: menu, music, transitions)
- Main menu: animated 3D backdrop (src/ui/menu_backdrop.gd): your car + paint on a turning glossy
  turntable, glowing ring, sweeping coloured spots, sparks (preset-scaled), gently circling camera;
  menu column left-aligned, scrim 0.35. NOTE: SubViewportContainer needs set_anchors_and_offsets_preset
  (anchors alone left it 0×0).
- Menu music: original 8-bar A-minor loop at 96 BPM (SfxSynth.build_menu_music: pad, pluck arpeggio,
  sub bass, soft kick/hat), built once on a WorkerThreadPool task; Audio.menu_music(on) cross-fades;
  every non-overlay Screen turns it on, MatchSession.setup turns it off.
- Transitions: autoload Transition (fade through dark 0.16 s / back 0.24 s, blocks taps while covered);
  UiKit.go uses it. Screens over a live 3D scene fade only their content column.
- Click sounds were already on every UiKit control (confirm/tick/back); test asserts menu buttons click.
- Tests 354/354, LAN basic + tolobby pass.

## 2026-12-13 — 0.11.0 car rework (shipped)
- tools/models/build_cars.gd: loft() = smooth lofted body from rounded cross-sections ({z, w, yb, yt,
  tw, n, x}), shared verts → smooth normals, flat end caps, winding auto-fixed; MeshBuilder.build(name,
  false) keeps those normals. New wheels for every car: tread + rounded shoulders, 5-spoke rim, lip, hub,
  brake disc; red calipers on the body (don't spin). Fulmine redone with loft (canopy, roof, intakes,
  mirrors, splitter, diffuser, exhausts). Review scene: tools/models/car_lineup.tscn (screenshots/cars_*.png).
- All 7 cars lofted: Nordvind (bubble roof, strut wing), Monarque (two-tone side curve, horseshoe
  grille, fin), Fulmine (wedge canopy), ApexF (needle nose tub), VentoArte (teardrop canopy, haunches,
  quad exhausts), Albion (teardrop canopy, scoops, active wing), LetsGo (soft rounded box, eyes). Mirrors,
  splitters, diffusers, exhaust tips; lighter reflective glass. Budget test: < 12k triangles per car,
  surface/node contract kept (test_cars). Hitbox unchanged (ball). Tests 355/355.

## 2026-12-13 — 0.11.1 (new map 9: Sakura Temple)
- Sakura Temple: chinese_garden HDRI, bicolour_gravel floor, castle_wall_slates walls with red lacquer
  beams + tiled caps, cover = shrine pavilions, corners = five-tier pagodas, cherry trees in bloom,
  bamboo, torii gates, glowing stone lanterns, koi pond with koi, white cranes, petals always falling.
  Shifts: SPRING SHOWER, MORNING MIST, FALLING LANTERN. Synth temple ambience (breeze, chimes, bell).
  Assets fetched + import-fixed + ledgered. Soak clean.
- Tests 356/356.

## 2026-12-14 — 0.11.2 (new map 10: Scrapyard)
- Scrapyard: industrial_sunset_puresky HDRI, brown_mud_rocks_01 floor, rusted-sheet walls, cover =
  stacks of three crushed cars, corners = magnet crane towers, scrap heaps + tyre piles outside, a big
  magnet crane swinging a wreck, burning oil drums, crows, a junkyard dog (circle clears the corners,
  test). Shifts: STORM, SMOKE, CAR DROP. Soak clean. Tests 357/357.
- Next (coordinator 01:50Z): turret polish, then optimization/polish passes of my own choosing.
  Always arm a wake-up after a stop.

## 2026-12-14 — 0.11.3 (turret polish)
- Own gunshot synth "turret_shot" (crack + thump + action clack) for the turret; small camera kick on
  each of my own rounds (scaled by the shake setting); bullet holes on walls where rounds hit (ring
  buffer of 120 in one MultiMesh, facing the shooter); reload ring around the crosshair. Tests in
  test_turret (8). Tests 360/360.
- Next: optimization/polish passes of my own choosing (mobile).

## 2026-12-14 — 0.11.4 (mobile: AO maps out)
- Themed materials (ThemeKit.pbr) no longer sample ambient-occlusion maps (one texture read per pixel
  saved); the Android export excludes every unused *_ao.jpg (harbor's asphalt_track + rusty_metal_02
  keep theirs). test_apk_textures enforces the exclude list for any new texture set. APK 96 → 86 MB.
- Tests 362/362.

## 2026-12-14 — 0.11.5 HOTFIX (phone play test)
- Profile page had no Back button → back_target = MENU. New test: profile, garage, settings, credits,
  host/join all have Back and Android's system back (NOTIFICATION_WM_GO_BACK_REQUEST) returns to menu.
- "No auto gun": investigated. Hold-to-fire was NOT broken: new touch-path test (touch Fire held 70
  ticks → >2 rounds) and a new LAN scenario `autofire` (client holds Fire → host fires its turret 20×)
  both pass. Root cause is feel: 4 rps / 10 rounds / 2 s reload read as semi-auto. Retuned to a real
  automatic: 0.12 s cadence (~8 rps), 24-round magazine, 2.2 s reload, 5 hits per plate (balance), bloom
  0.9°/round. Cadence-dependent tests now derive timing from the weapon data (stricter, not weaker).
- Tests 365/365, LAN 16/16 (autofire added).

## QUEUED (owner, via coordinator) — do in this order
CURRENT (19:37Z, ANDROID ONLY; PC build cancelled 19:34Z and reverted in 0.9.9; mobile maxing = top priority):
   GPU pass done (0.10.0 textures+probes, 0.10.1 preset scaling). Next:
   (1) DONE 0.10.2/0.10.3. UI update: better main menu with animated background, menu music, click sounds, smooth screen
       transitions; full Profile page (name, age, profile picture from a preset set; device-only);
       player names floating above cars in matches, synced over LAN.
   (2) DONE 0.11.0. Car model rework: sharp, realistic shapes/materials/detail within frame budget, same hitbox.
   (3) Maps 9 (sakura 0.11.1) + 10 (scrapyard 0.11.2) done → turret polish → optimization/polish passes.
OLDER ITEMS (done unless noted):
0. NEW ROUND (2026-12-13 19:24Z): 1 optimize+hotfix (soak) → 2 more maps → 3 roof turret gun
   (visible, aims, recoils; muzzle flash, recoil, spread, tracers, impacts, reloads; LAN-synced;
   same hitbox). Realism push only where it costs no frame rate.
1. ~~Desert map (0.8.6)~~ done.
2. ~~HOTFIX~~ done in 0.8.7. Was: right after the maps (owner: "After the maps"), from his 0.8.1 phone play test:
   (a) FPS capped at 60, never 120 → respect display refresh rate on High/Ultra;
   (b) full-auto: holding Fire keeps shooting automatic weapons;
   (c) Fire unreliable / sometimes doesn't fire → find cause on the real touch path;
   (d) crate items "not usable, no effect" → each crate item must work and visibly do something.
3. ~~New APK icon~~ done in 0.8.8. Was: (owner: "it's kinda lame"): bold, readable small, adaptive fg/bg, battle car mid-drift
   with sparks on a strong colour; send a picture with the build.
4. Then overnight improvements (brainstorm/research, pick best, ship builds); Ultra perf pass.
   Re-arm a send_later wake-up ~5 min after each usage reset.

## 0.11.6 — slower karts, bigger yard, 12 s crates (2026-12-14, play-test request)
- Yard 80 m → 104 m (tiles 10 → 13) on every map. `GreyboxArena.layout_base` (80) + `layout_scale()`
  scale all hand-placed layout (cover, ramps, pad, poles, spawns, bot lap, crates, beacon) on X/Z; themes
  already follow `half`. Containers keep real size; 4 more stacks as outer cover; 12 crate spots (was 8).
- max_speed 22 → 19. Camera: distance 6.8, height 3.3, look-ahead max 4 (FOV kick is speed-relative).
- crate_respawn 12 s in every mode (+ ModeDef default). test_crates updated per owner (was 5 s).
- Bots: hunt/beacon/shield-detour ranges × layout_scale; L2 bots hunt with the pistol while every crate
  is respawning.
- Tests 369/369 (new tests/integration/test_yard_scale.gd; test_bots reads the wall bound from the arena).
  LAN 16/16. Soak harbor/volcano/scrapyard/neon: bots never stuck/fallen/out of bounds (k0 = idle player slot).

## 0.11.7 — crate arrow + per-map render audit (2026-12-14)
- Owner: Unity rebuild skipped for now (blocked: Unity hosts not allowed + license needs owner's Unity ID).
- Render audit at HIGH on the 104 m yard (Xvfb/lavapipe; counts only, fps meaningless): 128–183 draws,
  339–391 objects, 43k–148k triangles per map (winter highest). Well inside a flagship's budget, and
  shadows are already budgeted per preset, so no blind cuts without phone numbers.
- HUD: unarmed player gets a green diamond at the screen edge pointing to the nearest active crate when
  it's off screen; rival threat-arrow range scales with the yard. Test in test_spec_screens. Tests 370/370.

## 0.12.0 — RACE MODE R1 (2026-12-14, owner: skip Unity, build a shoot-while-racing mode)
- Owner choices: Cup of circuits (each race on one themed track), smashed = respawn at last checkpoint.
- Research + sources: docs/research/race_mode.md. Design decisions: DECISIONS.md.
- Track "Riot Ring" (760 m, 14 m road, hairpin r≈8 m, S-section, 2 boost pads, 4 crate rows) as
  data/tracks/riot_ring.tres → TrackPath (centreline maths) → RaceTrack (GreyboxArena subclass: road
  chunks with painted lines + rubbered line + wet, kerbs, barriers, start gantry with countdown lamps,
  trackside cover, lamp posts + painted light pools on night venues). All 10 themes dress it.
- RaceMode: countdown, weapons held 3 s after GO, key gates, net line crossings, live order events,
  respawn at checkpoint, finish + 20 s grace, race points. Race bots: pure pursuit + bend braking,
  crates only ahead, shoot rivals ahead, use items within 5 s. Race pistol 9 rivets/plate.
- HUD RacePanel (place, lap, lap time, countdown/GO, WRONG WAY, FINISHED), minimap draws the circuit,
  lobby Race + Laps, menu Practice Race, benchmark --mode=race, LAN scenario `race`.
- Tests 387/387, LAN 17/17. 7-bot 3-lap race: all finish, ~2 min, ~48 hits / 25 smashes, no stuck.
  Race venues 154–167 draws at HIGH (same as the yard).
- Next: Cup (3–4 tracks, points across races, podium), more realism (grandstands, tyre walls, spray,
  boost speed lines), bot difficulty.

## 0.12.1 — RIOT CUP (2026-12-14)
- 3 new circuits: Canopy Run (715 m, jungle), Dune Sprint (641 m, desert, fast), Neon Hook (744 m, neon,
  technical). Riot Cup = Riot Ring@harbor → Canopy Run@jungle → Dune Sprint@desert → Neon Hook@neon.
- Cup flow: points by driver name in settings, results show cup table + Next race (host) / New cup,
  Practice Race = the Cup (carried across scene reloads), lobby "Race event" (Cup or single circuit),
  practice --track=<id>.
- FIX (also brawl Rematch over LAN): inputs carry the match id; a straggler from the old match no longer
  gets clients dropped right after Rematch/Next race.
- Tests 394/394, LAN 18/18 (new `cup` scenario: two races back to back).
- Next: trackside realism (grandstands, tyre walls, spray, boost speed lines), bot difficulty, more cups.

## 0.12.2 — RACE GUNS + RACE MINIMAP (2026-12-14, owner request)
- Race crates drop guns by rarity: Pistol 40% (common, 15 rds), Assault Rifle 27% (rare, 30, full auto),
  Shotgun 18% (epic, 6 shells x 8 pellets), Sniper 10% (legendary, 5, a plate per hit, 80 m), Rocket
  Launcher 5% (mythic, 3 rockets, 4.5 m blast). Guns load into the turret, then the pistol returns.
- HUD: pickup callout + weapon line in rarity colour (theme styles), gun ammo. Race minimap: me green
  (outlined), rivals white, crates gold. Crates in pairs. Race bots use guns.
- Tests 402/402 (new test_race_guns 8). LAN race/cup/smash PASS.

## 0.12.3 — IN-APP UPDATER (2026-12-14, owner request)
- Updater (src/net/updater.gd, data/updates.tres): GitHub releases/latest → newer? → dialog (version,
  notes, size) → download to user://updates → Android installer. Launch check (Android, once per run,
  Settings toggle) + Settings > Updates tab. APK requests REQUEST_INSTALL_PACKAGES.
- scripts/publish_release.sh: export, verify signer == scripts/release_key.sha256, create release
  v<version> with docs/release_notes/<version>.md, upload torque_riot.apk. FROM NOW ON publish every build.
- Tests 409/409 (test_updater 7: incl. real check + download from a local server).
- Open: owner keeps a backup of the release keystore (offered); UPD-02 manual phone test.
- BLOCKED (owner decision): this cloud session may not create GitHub Releases (403); pushing a GitHub
  Actions release workflow was denied by the permission check. Nothing is published yet, so the
  updater finds nothing. Options sent to the owner: (1) owner allows pushing the workflow + adds two
  repo secrets (key + password), (2) owner uploads each APK as a release by hand, (3) Obtainium on top
  of either. Drafted workflow kept out of the repo. Release key is only in this container: owner
  should keep a backup (offered).

## 0.12.4 — TRACKSIDE REALISM (2026-12-14)
- RaceTrack: grandstand + bobbing crowd (one MultiMesh, crowd.gdshader) on the start straight (first
  clear spot/side), tyre walls (10-sided cylinders, bends < 20 m radius, outer side), 3-2-1 brake boards
  (3 MultiMeshes, generated stripe textures). All placements checked clear of every part of the road.
- arena.keeps_clear(): winter ice sheets + volcano lava veins skip the race road.
- Juice KickUp per kart: MapTheme.kick_up dust/snow (desert, scrapyard, volcano, galactic, winter),
  spray in rain; off below 7 m/s; particle count scales with the preset.
- Cost: harbor race HIGH 167→173 draws, 61k→73k triangles. Tests 413/413, LAN race PASS.
- Updater publishing still waits on the owner (see 0.12.3). release notes written for 0.12.4 anyway.

## 0.12.5 — BOT DIFFICULTY (2026-12-14)
- data/bots/{easy,normal,hard}.tres (BotDifficulty: level, throttle cap, reaction time, race corner
  speed). Normal = previous bots exactly. Lobby "Bot difficulty", main menu "Bots: …" for Practice.
- Measured: 1-lap race, 3 hard vs 3 easy bots → hard place better (test).

## 0.12.6 — FRONTIER CUP (2026-12-14)
- 4 circuits designed with the layout script + an auto-relax step (pull the tightest spot's control point
  toward its neighbours until bends >= 8.5 m; keep sections > 22 m apart, extent <= 89 m): Frost Run 769 m,
  Ember Speedway 623 m (oval + 2 chicanes), Petal Esses 603 m, Scrap Alley 686 m.
- Frontier Cup (winter, volcano, sakura, scrapyard); CupDef.order; RaceMode.cups(); main-menu
  "Race: <cup>" picker (profile practice_cup); lobby Race event lists every cup + circuit.
- Tests 419/419 (bot laps all 8 circuits), LAN cup PASS.

## 0.12.7 — STAR CUP (2026-12-14)
- Orbit Ring (galactic, 685 m) + Reef Run (underwater, 667 m); TrackDef.reverse (same points, the other
  way, same start line): Riot Ring Reverse @ neon, Dune Sprint Reverse @ harbor. Star Cup = those four.
- All 10 maps host a cup race; 12 circuits. Trackside test covers every circuit. Tests 420/420.

## 0.12.8 — SLIPSTREAM + LAP RECORDS (2026-12-14)
- RaceMode.draft_target/drafting/speed_mult_for: 3–16 m behind, ≤2.2 m off line, both ≥10 m/s, 0.5 s
  build → +8% cap (host). HUD shows SLIPSTREAM from geometry on any peer.
- Best laps per circuit in Prefs profile.best_laps; NEW LAP RECORD popup; BEST in the lap line.
- Tests 423/423, LAN race + cup PASS.

## 0.12.9 — RACE RESULTS TABLE (2026-12-14)
- RaceMode.race_rows (place, name, time/gap/DNF, best lap, points) -> results RaceTable. Tests 424/424.

## 0.13.0 — TIME TRIAL + GHOST, MENU GRID (2026-12-14)
- practice_mode "time_trial": race alone (no bots/crates/pistol), 5 laps, circuit from profile
  practice_track. GhostLap records the local car at 20 Hz; a best lap is saved to user://ghosts/<track>.json
  and replays as a see-through KartVisual (preview, ghost look).
- Main menu: two grids (8 actions; Map/Bots/Race cup/Trial circuit) — fits a phone screen, no scroll.
- Tests 427/427.

## 0.13.1 — PAINT FINISHES (2026-12-14)
- GarageOptions finish_* arrays (Gloss/Metallic/Matte/Chrome) + apply_finish; look/sanitize/bot_look carry "finish"; 4 more paints. Tests 430/430, LAN basic PASS.

## 0.13.2 — STATS & ACHIEVEMENTS (2026-12-15)
- PlayerStats (Prefs profile.stats), data/achievements.tres (12), StatsTracker in the HUD (local events + callouts), Stats screen from Profile. Tests 434/434.

## 0.14.0 — REALISM STAGE 1: SCANNED WORLD (2026-12-15)
- Owner: next major update = push graphics/cars/maps/guns toward UE5 realism (size up to 3–4 GB).
  Plan: docs/plans/realism_overhaul.md (stages 1–6; honest limits: no Lumen/Nanite; Mobile renderer default;
  Forward+ "Cinematic" APK as a test later).
- fetch_assets.py: Poly Haven models (glTF+bin+textures) + test. fix_texture_imports covers model textures.
- tools/models/bake_props.gd: imported scan → merged → Godot LODs → level nearest the budget → compacted →
  assets/models/<slug>/<slug>_prop.res (materials copied; textures external). glTF/bin excluded from APK.
- data/props/prop_sets.tres + ScannedProps: per-theme + "_race" sets; circuits beside the road (clear checks),
  yard ring outside the walls; MultiMesh per kind per map quarter; prop_density per preset; no shadows.
- HDRIs 1k → 2k. Jacaranda dropped (decimation stripped its leaves).
- Cost: harbor race HIGH 225 draws / 229k tris (was 173 / 73k); APK 86 → 397 MB. Tests 437/437, LAN PASS.

## 0.14.1 — REALISM STAGE 2: LIGHT AND LENS (2026-12-15)
- Owner: the overhaul's final release is 1.0.0 (official version, AAA bar where the phone allows).
- LookDev: per-map grade (MapTheme grade_* → 16³ LUT), lens dirt (glow_map) on HIGH+; preset grading /
  lens_dirt / soft_shadows (RenderingServer directional soft shadow quality); RaceTrack road probes every
  150 m; contact-shadow MultiMesh under scanned props. Cost unchanged (226 draws / 229k at HIGH).
- MEDIUM > HIGH draw calls is by design: MEDIUM swaps real rival headlights for cheap fake cones.

## 0.14.2 — REALISM STAGE 3: REBUILT CARS (2026-12-15)
- tools/models/build_car_textures.gd → assets/textures/cars/ (tyre albedo+normal, disc albedo+normal,
  flake normal; "original", ledgered as a folder). AO exclude pattern added for the folder (none exist).
- build_cars.gd: loft sections joined by Catmull-Rom (LOFT_SUB 3, ring 28); lathe() for tyres (profile
  with texture v), rims (lip + barrel), discs (planar UVs); concave double/single spokes per car; hub +
  lug nuts; calipers behind the axle; cabin() cockpit; projector() lamps; trim/interior materials.
- CarMaterials (src/kart/car_materials.gd): shared rubber/disc/glass overrides by surface name; flake via
  GarageOptions.finish_flake (data/garage.tres) — scrap kart keeps its own maps.
- Budget: existing test_cars cap 12k tris/car kept (first build was 15k; trimmed segments to fit).
- car_lineup.tscn now lit by an HDRI sky (+ --close --car=N single-car close-up).
- Cost: harbor race HIGH ~208 draws / 258k prims (12 s run; 0.14.1: 226 / 229k), MEDIUM 176k (153k).
  Tests 444/444, LAN basic PASS.

## 0.14.3 — REALISM STAGE 4: GUNS (2026-12-15)
- Owner (via the chat session): keep working through the remaining resets; 1.0 by tonight IST. Plan sent:
  stage 4 → stage 5 (Cinematic Forward+ test APK) → 1.0.0; stage 6 (baked lighting) after 1.0.
- Poly Haven CC0 scans: service_pistol (bake SKIP keeps one pistol, no magazines), bolt_action_rifle_7_62,
  ammo_box → *_prop.res via bake_props (3.8k / 2.1k / 1.1k tris).
- GunLook (src/combat/gun_look.gd, data/guns/<weapon>.tres): model/parts, recoil kick+climb, flash,
  tracer speed/length, sound body+tail. Turret.set_gun on weapon_changed; climb settles after CLIMB_HOLD.
- Juice: tracers travel (tween), impact on arrival (rounds_landed); holes placed at once (test_turret);
  wall dust = theme.kick_color (else CONCRETE_DUST); car hits: paint chips + hit_metal; ricochet 1 in 3.
- SfxSynth: gun_pistol/rifle/shotgun/sniper/rocket, shot_tail, ricochet, hit_metal. Audio.recent_sfx.
- Fixed: muzzle flash quad drew as a square (ADD blend without alpha transparency).
- Cost: harbor race HIGH ~203 draws / 279k prims. Tests 449/449, LAN race PASS.
- 0.14.3 APK first came out at 442 MB (over the 400 MB file-send limit). fix_texture_imports.py now sets
  process/size_limit=1024 on scanned-model textures (2K sources kept): APK 210 MB, no visible change.

## 0.14.4 — REALISM STAGE 5: CINEMATIC TEST BUILD (2026-12-15)
- export preset "Android Cinematic" (preset.2): custom_features=cinematic, com.torqueriot.game.cinematic,
  "Torque Riot Cinematic"; project.godot rendering_method.cinematic="forward_plus". scripts/export.sh
  android-cinematic → builds/android/torque_riot-cinematic.apk (release key).
- GraphicsPreset forward_plus_only/ssr/ssao/ssil/volumetric_fog/sdfgi; CINEMATIC = ULTRA + all five.
  GraphicsSettings.available_presets()/first_run_preset(); Settings lists available ones only.
- GreyboxArena applies the five env flags; volumetric fog density = theme fog × VOLUMETRIC_FOG_MULT.
- Updater.updates_allowed(): false in the cinematic build (check() and launch check).
- Forward+ CINEMATIC render on lavapipe: no errors; visible haze, contact AO, softer bounce (modest).
- REAL-05b (manual): owner's phone benchmark of both apps. Tests 453/453.

## 1.0.0 — OFFICIAL RELEASE (2026-12-15)
- Polish: turret weapon mount (turntable, cradle plates, trunnion, shield, electronics box); door mirrors
  on stalks with chrome faces (build_cars mirror()); turret height = roof under it (KartVisual
  _roof_height, ROOF_WINDOW) — it hovered over canopies on cars with tall wings.
- Verification: tests 453/453; LAN all 18 scenarios PASS; soak harbor/desert/winter-race clean (k0 =
  idle player slot); harbor race LOW 208/103k, MEDIUM 268/199k, HIGH 231/284k, ULTRA 227/329k.
- Docs: release_notes/1.0.0.md, DECISIONS (overhaul → 1.0), README (Cinematic app).
- After 1.0: stage 6 baked lighting (1.0.x); REAL-05b phone benchmark from the owner.

## 1.0.1 IN PROGRESS — baked AO done, release HELD (2026-12-15 ~11:00Z)
- Stage 6 check: LightmapGI has no bake() outside the editor in 4.7.2 (ClassDB: only bake_quality), and
  venues are generated in code → real lightmaps need the laptop editor + venues saved as scenes.
- Done instead: BakedAO (src/gfx/baked_ao.gd): ground strips at barrier/yard-wall feet (MUL, vertex
  colours), barrier faces shaded by height, contact patches under tyre stacks. test_baked_ao 2/2.
- BLOCKER (stopped per the two-failed-fixes rule): test_bot_difficulty::test_hard_bots_beat_easy_bots
  fails in the full suite (hard 12 vs easy 9), passes alone. Not caused by AO: Jolt body ids depend on
  what earlier tests created, and the 1-lap 6-bot race is chaotic. Probe (same race, 6 physics states):
  hard wins only 2–3/6. Why: hard bots lead and get shot from behind by easy bots holding crate guns
  (race 0: 3 of 5 smashes were easy→hard). Tried (reverted): hard corner_speed 13 (no effect: the
  tight-bend rule barely triggers on riot_ring); hard rear-defense fire (worse: 0/6).
- Asked the owner: (a) make Easy weaker in combat (longer reaction, no/limited crate guns) so the
  difficulty shows in races, or (b) change the test's race to weapons off (his call: it changes a test).
- RESOLVED (owner: "do what you think is the best" → option a): root cause = Easy's throttle_cap only
  scaled acceleration (speed cap identical), so Easy matched Hard on straights. Now a top-speed cap too;
  Easy reaction 1.2 s, crate_chance 0.25 (hash pick); Hard overtakes (RACE_PASS_*). Normal unchanged.
  test_bot_racecraft 3/3; full suite 458/458; LAN race/cup PASS; LAN basic 3 of 4 runs PASS — the
  failure is the known start-up dip in clientB snapshots/s (also visible at 1.0.0), not a regression.
- 1.0.1 shipped (baked AO + bot racecraft).

## 1.0.2 — update check fix (2026-12-15)
- Owner (via chat session, 16:31 IST): "Auto update is broken btw, gives 404 error". Cause: the repo
  (public) has 0 GitHub Releases — this session can't create them (403) — so releases/latest is 404.
- App: 404 → {"none_published": true}; Updater.status_text() used by Settings ("No update has been
  published yet. You have build X."). docs/UPDATES.md: "Publishing by hand" steps for the owner.
- Real fix needs the owner: publish releases by hand, or let a build machine publish (still open).
- Tests 460/460.

## IMPROVEMENT ROUND (owner via session_0112WPKCzDbaswqmZDbkBJ5d, 19:31Z): "keep working", one build each
- Plan: 1.0.3 garage rims/calipers → 1.0.4 slipstream wind + distance-muffled guns → 1.0.5 small-screen
  race HUD → 1.0.6 race weather → 1.0.7 MEDIUM budget per circuit → 1.0.8 better car bodies.
  Fallback send_later wake-up trig_01WB5mnfn8o1vGZhecdaYEFJ (23:33Z); re-arm as work continues.
## 1.0.3 — rims and calipers (2026-12-15)
- GarageOptions rim_*/caliper_* (index 0 Stock), rim_material()/caliper_material() shared per choice;
  look keys rim/caliper (Prefs defaults, sanitize, bot_look); KartVisual._apply_parts; Garage pickers.
- BUG FOUND: glTF import numbers repeated material names per mesh (rubber2, disc2, plate2...), so only
  WheelFL got CarMaterials tread/disc and HullPlateR was never painted (scrap kart too). Fixed with
  KartVisual.surface_kind() (strip trailing digits). Regression test in test_garage_parts.
- Tests 465/465, LAN basic PASS.
## 1.0.4 — race audio (2026-12-15)
- SlipstreamSound (src/audio/slipstream_sound.gd): local racer only, wind_tow loop, level 0..1 follows
  RaceMode.draft_target, pitch up once drafting. Created in MatchSession for the local kart in races.
- Juice.shot_layers(): beyond FAR_SHOT (40 m from camera / local car) only "shot_far"; _maybe_whiz():
  rival round within WHIZ_RANGE (2.5 m) of the local car (not a hit) → "whiz" at the closest point.
- Audio pool: attenuation filter 3500 Hz / -24 dB. New clips shot_far, whiz, wind_tow (levels checked).
- Tests 468/468, LAN race PASS.
## 1.0.5 — HUD fits every phone (2026-12-15)
- Screenshots at desktop DPI hid the problem (touch buttons are dp-sized from screen DPI). Added
  TouchControls.dpi_override + screenshot runner --dpi= / --ui-scale= to render phone layouts.
- Found: BACK covered the race standings; weapon hint under DRIFT on small phones / UI scale 1.3;
  left-handed mirror put BACK on the timer. Hud.text_layout(safe, touch_rects) now places text around
  the real button rects (test_hud_layout: 8 device cases). RacePanel.layout(safe, shift).
- ParticlePool: sparks are thin rods aligned to velocity, 5-10 cm, shrinking (were 6-14 cm blobs).
- Known, pre-existing: test_hud_events::test_kill_feed_and_popup fails when run alone (First Blood
  achievement popup replaces SMASHED on a fresh stats file); passes in the full suite. Not changed.
- Tests 469/469.
## 1.0.6 — race weather (2026-12-15)
- RaceMode.WEATHERS/WEATHER_NAMES/weather_of(); settings "weather" (lobby RaceWeather, Practice
  PracticeWeather → Prefs race_weather → drive_test settings; --weather= for renders).
- MatchSession: race + non-changing weather → shifts.enabled = [] and HarborShifts.set_weather():
  storm = _apply("rain") all race (grip, wetness, particles, theme storm fog), fog = race_fog_mult 4.
- Main menu: driver chip moved into the header (the 5th practice option made the menu scroll).
- Tests 473/473, LAN race PASS.
## 1.0.7 — Medium budget per circuit (2026-12-15)
- RenderBudget (src/gfx/render_budget.gd) static estimate + test_render_budget (venue ≤230 draws /
  ≤280k tris on MEDIUM, car ≤32, turret ≤6). Benchmark --track=. Table: docs/perf/medium_circuits.md.
- Turret mount + roof ring: one shared ArrayMesh (2 surfaces); harbor skyline merged, aviation lights 3
  MultiMesh blink groups; galactic crystals share 3 colour materials; scrapyard crushed trim shared.
- Cars ≈ half the draws in a race (~26 + turret per car). Floor 7×7 chunks kept (light limit).
- Tests 477/477. (1.0.8 fender work started in build_cars.gd + test_car_fenders.gd, not in this commit.)
## 1.0.8 — wheel arches (2026-12-15)
- build_cars.gd fenders(): per wheel an arc shell (paint) + lip + liner (trim), ±68°, gap 1.8 cm, inner
  edge sunk into the body; finish(..., arches) false for Apex F and Let's Go.
- Gotcha: MeshBuilder.add() → SurfaceTool.append_from() into an INDEXED surface silently drops an
  unindexed mesh's vertices. Index (st.index()) before committing; orient with _orient_to_normals.
- test_car_fenders checks paint coverage over each tyre by barycentric point-in-triangle.
- Tests 478/478.
## 1.0.9 — gun feel (2026-12-15)
- GunLook camera_kick, haptic_ms, sound_action, action_delay (data/guns). Juice._buzz() (no hit-stop),
  kick = max(kick, look.camera_kick). shotgun_pump / bolt_cycle clips. Action delay = Timer child of the
  car (a create_timer lambda capturing the car errored when the car was freed first).
- Not done (deliberately): overtaking for Normal bots — 1.0.1 promised Normal stays unchanged.
- Tests 480/480, LAN race PASS.
## 1.0.10 — rear detail (2026-12-15)
- build_cars.gd louvres(z0,z1,y0,y1) on the deck line (yt from the loft sections), diffuser_fins(z,y)
  (4 carbon fins), exhaust(pos,r,len) chrome + trim bore. car_lineup.tscn --rear for back views.
- Tests 481/481.
## 1.0.11 — brake marks + Mobile multiply fix (2026-12-15)
- RaceTrack._build_rubber(): one multiplied ribbon mesh "BrakeMarks" (BakedAO.material()), MARK_SETS
  streak pairs per bend tighter than MARK_BEND, laid MARK_FROM..MARK_TO m before it, clamped to the road.
  The rubbered racing line was already in race_road.gdshader ("rubber"), so no groove mesh.
- GOTCHA (Mobile renderer): BLEND_MODE_MUL came out at k/2, because colour is kept at half scale in the
  10-bit buffer. Multiply materials now feed BakedAO.mul_gain() (2 on Mobile, 1 on Forward+); albedo_color
  and gradient colours are sRGB (convert with linear_to_srgb). Measured: white → unchanged, 0.5 → 0.49.
  This lightens the 1.0.1 AO strips and 0.14.0 prop contact shadows to their designed values.
- test_track_rubber, test_mul_blend (fails with gain 1). Review scenes tools/models/track_check (--props),
  tools/models/mul_check.
## 1.0.12 — engines (2026-12-15)
- EngineVoice (src/audio/engine_voice.gd) + data/engines/*.tres; CarRoster.engines maps the 8 cars.
- EngineSound rewrite: 2 seamless loops per voice (LOW_AT 1.6×idle, HIGH_AT 0.62×redline), pitched by
  rpm and equal-power cross-faded; formants scale with the loop (consistent timbre across the fade).
  Synthesis: one pulse per cylinder per cycle (uneven/rough per voice) → 2 resonators, filtered twice
  round the loop for a clean seam. ~12 ms/loop desktop; built in Audio.warm_sfx (EngineSound.warm_steps).
- Gears: geometric ratios from first_gear_top to TOP_REDLINE; upshift at 0.97 redline, downshift only
  when the gear below has room (no hunting). Turbo whistle loop + blow_off; exhaust_pop on lift / shifts.
- Every kart gets an Engine (not headless; MatchSession.force_audio for tests). Opponents: doppler
  PHYSICS_STEP (karts and camera move on physics ticks; IDLE_STEP would spike on double ticks).
- Remote (snapshot) karts: load from acceleration; your own car on a client: its input.
- Garage: tagline + engine name, "Hear engine", rev on pick (EngineSound.rev_clip).
- I can't listen here: checked with an offline render → spectrogram (harmonics climb, drop on shifts).
## 1.0.13 — tyre sounds (2026-12-15)
- TyreSound (src/audio/tyre_sound.gd): squeal (slip > 2 m/s or drifting, + per tier), rumble (kerb share
  of the two wheel tracks × pace; pitch = speed / 0.6 m ridges), crunch (run-off share), hiss (arena
  wetness > 0.5 and MapTheme.wet_weather). Your car plays all four; others only the squeal.
- RaceTrack.surface_at(p, i) + _kerbed(i) (the rule _build_kerbs uses). MapTheme.wet_weather false for
  desert, galactic, underwater, volcano, winter.
- Loops: band-passed noise run twice round the loop (seamless); built in Audio.warm_sfx.
## 1.0.14 — race gaps, best-lap delta, client race clock (2026-12-15)
- RaceTiming (src/modes/race_timing.gd): per screen, timing points every 10 m; gap = when each car passed
  the last point both passed; lap splits per car; completed/finished_lap_splits (the host's race_lap event
  and this screen's line crossing can be a frame apart).
- RacePanel.tower(): top 4, or leader + ahead + you + behind; gaps "%+.1f" (- ahead). Hud uses it in race.
- Lap line: "  %+.2f" vs Prefs profile best_splits[track] (saved with a new best lap).
- BUG FIXED: LAN clients never advanced RaceMode.race_time (host_tick is host only) → race clock and lap
  timer at 0:00 on clients. BaseMode.client_tick + RaceMode.client_tick; race_go / race_lap set
  started / lap_start on clients. LAN race check: client clock within 1.5 s at every finish (was 41-47 s off).
## 1.0.15 — camera views (2026-12-15)
- KartCamera.VIEWS chase/far/hood, set_view(), Prefs access.camera_view (live via Prefs.changed),
  "camera" input action (C, JOY_BUTTON_BACK). Hood: KartCamera.hood_point (CarRoster.hoods + cam_hood_up,
  cam_hood_back), bolted to the visual (no lerp), yaw = heading. Far: cam_far_distance/height.
- drive_test --camera= / --car= for renders. Renders: screenshots/camera_hood_fulmine.png, camera_far.png.
## 1.0.16 — named rivals (2026-12-15)
- RivalRoster (src/ai/rival_roster.gd) + data/bots/rivals.tres: 14 original characters with car id, paint,
  finish, decal, rims, calipers, horn. pick(n, seed) Fisher-Yates on the match seed (cups keep their field).
- MatchSession._host_spawn_all spawns bots with the rival's name + look (spawn broadcast carries both).
- LAN race checks the drivers' names agree on all peers and none is "Bot N".
## 1.0.17 — crowd + fireworks (2026-12-15)
- CrowdSound (src/audio/crowd_sound.gd) under each Grandstand (when audio is on): murmur + roar loops on
  the Ambience bus; excitement from the nearest fast car within 40 m (rise 3/s, fall 0.6/s) + cheer lift;
  drives crowd.gdshader bob_height/bob_rate. cheer() plays SfxSynth "crowd_cheer".
- Fireworks (src/fx/fireworks.gd) on the StartGantry: launch() = 8 CPU-particle bursts 0.3 s apart, round
  additive-free glow sparks, "firework" boom. RaceTrack.celebrate(); Juice calls it on race_finish place 1.
- track_check.tscn --fireworks for renders (screenshots/fireworks.png).
## 1.0.18 — brake lights + backfire flames (2026-12-15)
- KartVisual: braking (input; snapshot cars: decel > 6 m/s², 0.15 s hold), shared brake_material()
  (emission 3.5) swapped onto the taillight surfaces only on change. backfire() = one-shot flame
  CPUParticles3D, visible only while burning. EngineSound.popped -> visual.backfire (MatchSession).
- CarRoster.exhausts / exhaust_pairs (data/cars.tres; measured from the models' rear extents and the
  build_cars exhaust() calls); boost flame + backfire use POINTS emission on twin pipes; smoke at the tip.
- car_lineup --brake for renders (screenshots/brake_lights.png).
## 1.0.19 — crashes you feel (2026-12-16)
- Juice._physics_process: per kart, horizontal velocity change per tick >= 3 m/s that doesn't speed the
  car up = a crash (driving/drifting/boost stay under ~1 m/s/tick; boosts gain speed). Quiet 300 ms after
  hits, smashes, respawns, blasts. Crash: SfxSynth "crash" (-9..+3 dB), sparks, local shake + haptic 20-70 ms.
- TyreSound "scrape" kind: RaceTrack.wall_gap < ball radius + 0.2 at > 3 m/s; Juice sparks at wall_point().
- Test lesson: a 50-frame hard drift on a 14 m road hits the barrier (a real crash): use S-drifts.
## 1.0.20 — lighter audio + kerb haptics (2026-12-16)
- Measured the 1.0.12-1.0.19 per-frame cost: ~0.36 ms/frame desktop for 8 cars (docs/perf/presentation_cost.md).
- Loops pause below gain 0.01 (EngineSound.AUDIBLE) instead of -80 dB: 13 of 33 running in an 8-car race.
- TyreSound: opponents read surfaces every 4th frame. Juice: kerb ticks (8 ms / 0.12 s) when rumble > 0.3.
## 1.0.21 — rocket starts (2026-12-16)
- BaseMode.observe_held_input (MatchSession hands humans' held input to the mode while locked) +
  Kart.grid_throttle (engine revs on the grid). RaceMode._judge_starts at GO: pressed within
  race_rocket_window (1 s) -> race_rocket (host push to race_rocket_speed 9 m/s); earlier ->
  race_wheelspin (input_locked for race_wheelspin_s 0.7 s). Bots: BotDifficulty.rocket_starts (hard).
- RacePanel: ROCKET_HINT in the status line during the countdown; popup + sound for your start.
  Juice: backfire flame + boost sound on every rocket.
## 1.0.22 — victory lap (2026-12-16)
- BaseMode/RaceMode.autopilot(id): a finished human's car. MatchSession._autopilots: a BotDriver per
  such car (fire/rear stripped) replaces their input on the host.
- RaceTrack.tv_camera_points(): every ~55 m, 7 m outside the barrier (outer side of bends), 4.5 m up,
  clear of other road. KartCamera "tv" view: nearest camera with 12 m hysteresis (cuts, not pans),
  aims at the car, FOV zoom keeps ~3 m around it. Juice starts it on your own race_finish.
- drive_test --tv for renders (screenshots/tv_camera.png).
## 1.0.23 — tyre smoke (2026-12-16)
- Juice._update_tyre_smoke: "TyreSmoke" CPUParticles3D per kart (lazy; POINTS emission at both rear
  tyres), wanted when drifting, slip > 4 m/s at > 3 m/s, or RaceMode.spinning(id); hidden 0.2 s after
  the last puff fades. Colour TYRE_SMOKE_COLOR, or theme.kick_color on dust/snow maps.
- Careful: Juice already had SMOKE_COLOR (damage smoke). drive_test --drift for renders.
- 1.0.22 lesson: never edit source while an export runs (the first 1.0.22 export overlapped an edit;
  re-exported from a clean stash).
## 1.0.24 — race callouts (2026-12-16)
- Hud.feed(line) (smashes use it too). RacePanel._callouts: race_pos diff vs the previous order for the
  local car only (CALLOUT_AFTER 5 s after GO); race_lap: FASTEST LAP when beating the race's best so far.
## 1.0.25 — real high refresh, FPS counter, RTX UNLOCKED, optimisation (2026-12-16)
- Cause of the 60 fps cap (best evidence without the phone): project setting
  display/window/frame_pacing/android/swappy_mode defaulted to 2 (auto fps): Swappy picks its own rate and
  downgrades to what it can sustain (60). Now 0 = pipeline forced on, honours Engine.max_fps.
- DisplayRate (src/gfx/display_rate.gd): reads the panel's modes via AndroidRuntime/JNI and votes
  Surface.setFrameRate(hz, DEFAULT, CHANGE_ALWAYS) on Godot's SurfaceView (found by walking the view tree),
  on the UI thread. Unverified on a device: the FPS counter's 2nd line shows what happened.
- FPS caps 30..165 + Max; Prefs access.show_fps; DebugOverlay "FpsCounter" on its own CanvasLayer.
- RTX UNLOCKED preset (anisotropy 16, lod_threshold 0, 8192 shadows, 120 m) + GraphicsPreset fields.
- TrackPath.closest walks downhill from the hint (fallback: window search): race tracking 0.109 -> 0.051
  ms/frame, bots 0.205 -> 0.156, host tick 0.605 -> 0.492 (8 cars, desktop).
- Automatic releases: .github/workflows/release.yml pushed (needs secrets TORQUE_KEYSTORE_BASE64 /
  TORQUE_KEYSTORE_PASSWORD); keystore backup + steps sent to the owner. docs/UPDATES.md updated.
- Agents (owner: "swarm it"): aim assist and Thunder Cup run in worktrees with XDG_DATA_HOME isolation.
## 1.0.26 — Thunder Cup (2026-12-16)
- Four circuits designed by the lead with a Python copy of TrackPath (scratchpad tracks/check.py: lap,
  tightest radius, section gap, bounds) and built by a worktree agent (data, cup, tests, render budget list).
- First "swarm" result: agent work cherry-picked onto the session branch, then the full suite + LAN here.
## 1.0.27 — aim assist (2026-12-16, worktree agent, merged by the lead)
- CombatSystem: _assist_pick (score = off-angle / aim_assist_deg + dist weight; ties by id), track_assist
  per human per host tick (switch margin 0.3, stick 28 deg / 0.6 s), walls break locks (raycast),
  ASSIST_MAX_DEG 80 cap; assist_target read-only (HUD). BaseWeapon.intercept_time for rocket lead.
  Clients track their own lock for the crosshair (MatchSession._client_tick).
- aim_assist_deg stays 12: bots use it as their race firing tolerance.
## 1.0.28 — Bulldog (agent, merged) + crate perf (2026-12-16)
- Ninth car (build_cars.gd _bulldog), EngineVoice.supercharger whine channel, rivals Big Earl / Blower Bess,
  car_lineup 3x3 grid. Crate host tick 0.107 -> 0.017 ms.

## 1.0.29 (2026-12-16)
Far-away rival cars drawn as one merged mesh (CarLod, HLOD via visibility_parent). Fix: a turret gun swap now unlinks parts before freeing the old far node and removes it from the tree at once (queue_free left the name "Far" taken, so paths broke). 569 tests pass; LAN race passes.

## Photo mode (2026-12-16, worktree agent)
- PhotoMode (src/ui/photo_mode.gd, CanvasLayer 20, PROCESS_MODE_ALWAYS): Pause > Photo (offline only;
  PauseMenu.photo_requested -> Hud.open_photo_mode, the menu hands the pause over). Own orbit Camera3D
  under the session; HUD layer hidden; Exit restores the previous current camera, HUD, unpauses.
- Lesson: Mobile renderer DoF + MSAA blurs the whole frame; photo mode holds MSAA off (FXAA on) while
  DoF is on. Headless can't read the viewport back (frame_post_draw never fires): capture saves a blank
  frame there; `scripts/screenshot.sh photo_mode` renders the real thing.
- drive_test --photo [--photo-dof] for renders.

## Heat guard (2026-12-16, worktree agent)
- ThermalGuard (src/gfx/thermal_guard.gd): polls PowerManager.getCurrentThermalStatus every poll_s,
  hysteresis (hotter at once, cooler after cooldown_s), pure effective_cap rule; tuning in
  data/thermal_rules.tres (ThermalRules). -1 off Android = no-op.
- GraphicsSettings: thermal (injectable provider), thermal_tick(delta), effective_fps_cap(),
  heat_limit(), adaptive_active(), refresh_frame_cap() (Engine.max_fps + DisplayRate.request with the
  effective cap; saved choice untouched), signal frame_cap_changed(cap, heat_cap).
- Prefs access.heat_guard (default on) + Settings switch; DebugOverlay.counter_text adds the heat note;
  Hud feeds "Phone is hot — frame rate limited to N" once per match.
- Unverified on the phone: HEAT-GUARD-PHONE (MANUAL_TESTS.md#heat-guard).

## Daily Challenge (2026-12-16, worktree agent)
- DailyChallenge (src/modes/daily_challenge.gd): pick(date) pure (FNV-1a of the date -> PCG draws),
  gold_time, race_settings, record/best_on/streak_on pure with injected dates; save_finish/load_state
  on Prefs profile "daily"; watch(session) saves the local race_finish. Rules: data/daily_challenge.tres.
- Card: src/ui/daily_challenge.tscn (main menu "DailyChallenge"); Start sets DailyChallenge.pending and
  opens Practice; drive_test swaps in the challenge settings + car (look only). Results screen shows
  "Daily best" + gold verdict (Hud passes daily_lines). Quit moved into the picker grid (menu fit).
- Tests: tests/unit/test_daily_challenge.gd, tests/integration/test_daily_challenge_flow.gd
  (DailyChallenge.today_override pins the date; a 1-lap Dune Sprint run by a Hard BotDriver).

## APK size (2026-12-16, worktree agent)
- Release APK 220.3 -> 155.8 MB: skies ASTC HDR (-44 MB), props' ARM maps and terrain roughness at 512 px
  (-20.4 MB). Nothing unused was being exported (checked: deps of every _prop.res/glb/tres + code paths).
- ApkBudget (src/gfx/apk_budget.gd, data/apk_budget.tres) + tests/unit/test_apk_budget.gd: presets'
  exclude filters, per-group size limits, compressed skies, shipped-import total. Details docs/APK_SIZE.md.
- Lesson: Godot 4.7 stores APK assets uncompressed, so the APK grows by exactly the imported size; HDR
  textures with compress/mode=0 or 3 (Basis) stay RGBE9995, only mode=2 + hdr_compression=2 compresses.

## Tilt steering (2026-12-16, worktree agent)
- Settings > Controls: Steering Stick / Tilt (Prefs access.steering, default stick), Tilt sensitivity,
  "Calibrate (hold the phone as you play, tap)" -> access.tilt_neutral. Tuning data/tilt_tuning.tres.
- TiltSteer (src/input/tilt_steer.gd): pure roll/steer/smooth rules + per-tick sample; LocalInput
  uses it while building the InputFrame (key/pad steer wins); TouchControls ignores stick x in tilt
  mode and draws "Tilt to steer". Seam: TiltSteer.gravity_override.
- project.godot now enables the accelerometer + gravity sensors (Godot 4.7 default off).
- Lesson: on Android screen_get_orientation() is the requested orientation, and Godot only re-rotates
  sensor axes on a configuration change (a 180° landscape flip raises none) -> the turned landscape
  is detected from the gravity reading (screen-up axis pointing down).
- Unverified on the phone: TILT-STEERING-PHONE (MANUAL_TESTS.md#tilt-steering).

## Copy phone report (2026-12-17, worktree agent)
- PhoneReport (src/ui/phone_report.gd): build(snapshot) pure, collect() live, copy_to_clipboard()
  (last_copied for headless tests). Settings > Graphics bottom: "Copy phone report" (+ "Copied — paste
  it to the developer"), "Show the report" toggles a read-only TextEdit (new TextEdit styles in the theme).
- PhotoMode.last_saved_path / last_public_path (static) feed the Photos line.
- Tests: tests/unit/test_phone_report.gd, test_settings.gd::test_copy_phone_report_and_show_it,
  test_photo_mode capture asserts. MANUAL_TESTS.md: phone checks end with "Copy phone report".

## 1.0.36 (2026-12-17)
Owner phone report (OnePlus 15R): 60 Hz lock + 31 fps. Swappy frame pacing off; DisplayRate is the only refresh vote (+ View.setRequestedFrameRate), re-asked on resume; counter says when the phone keeps a lower rate. Heat guard reads real thermal status (NONE). ASTC HDR supported, skies 7/7. 636 tests pass, LAN race + basic pass.

## 2.0.0 REDLINE (2026-12-22)
Owner asked for a real car-racing mode, upgrades, detailed cars and an owner login. Built by six worktree
agents against docs/redline/CONTRACT.md, integrated here: physics/nitro/camera, 8 Blender-made cars
(tools/blender/README.md; 5 draws each), 3 circuits, career/hub/upgrades/owner login (hash of a private
owner key only), HUD/FX/synth audio, rivals/rules/LAN with client prediction. Exports used to lose packed
arrays (see DECISIONS): every export is now compared with the source.
Open: phone checks (look, sound, frame rate, LAN), event goal numbers, Agensi skills parked.

## 2.0.1 (2026-12-22)
Owner: menus "lame, boring, stuck together", ask RIOT or REDLINE first, optimise, auto update from 2.0.0; stuck behind
the keyboard on the owner login. New launch screen, two homes, every page rebuilt on UiKit.group/rail/footer
(docs/UI_STYLE.md "Menus"), keyboard handled once in Screen, sounds built on a worker, menu 3D follows the preset.
Measured headless (tools/perf/hitches.tscn): longest freeze after the first menu 158 -> 8 ms. Look at pages with
tools/screenshot/pages.tscn. Frame rate on the phone is still unconfirmed.
Shipped: v2.0.1 published by scripts/publish_apk.sh; 2.0.0's updater code found and downloaded it (hash equal).
864 tests and all 8 LAN scenarios pass (basic needs the machine to itself: three scenarios at once starve its snapshots).

## 2.0.2 (2026-12-22)
Owner: can't reach the last car, remove the 60 Hz text, the floating stick is awkward ("fixed, not floating").
TouchScroll (src/ui/touch_scroll.gd) lets a drag start on any button or card; garage arrows; fixed LEFT/RIGHT arrows
in REDLINE (Settings > Controls: arrows or fixed stick); FPS counter without the refresh rate. 871 tests, LAN basic and
redline pass. Next: hypercars, graphics/speed, extra modes in their own section (2.0 updates are REDLINE only).

## 2.0.3 (2026-12-23)
Twelve new REDLINE cars (20 in all), tools/blender/redline_super.py; Tyrfing R / Tyrfing Vmax are the owner's "Jesko and
Absolut" as original designs. New engine voices v6_hybrid, v8_mega_tt, electric. Ten more rivals. Paint no longer glitters
along the edges of openings (paint.gdshader). 872 tests, LAN redline and basic pass (basic must run on an idle machine).
Next: graphics and speed of REDLINE, then extra modes in their own section that leave the normal races alone.

## 2.0.4 (2026-12-23)
Graphics pass on REDLINE. Moving reflections: horizon.gdshaderinc `car_mirror`, fed by RedlineWorldLook.mirror_* through
global shader parameters (RedlineMaterials.mirror_world; zero = showroom) and each car's `travel`. house.gdshader rewritten,
roof.gdshader new, facade.gdshader mirrors the street. Whole frames timed against 2.0.3 (software renderer, idle machine,
tools/redline/show_shot.gd --cost): equal within the noise after skipping invisible work. Script cost with 8 cars: 1.6 ms a
tick (test_tick_cost), 0.75 ms a frame, so pixels are the limit, not scripts. Phone frame rate still unconfirmed.
Next: extra REDLINE modes in their own section.

## 2.0.5 (2026-12-23)
Owner: "different types of game modes too in a different section", read as: they should NOT touch the real race. New
src/redline/arcade/ (RedlineArcadeMode + four games, data/redline/arcade/*.tres), chosen by the setting "redline_arcade"
in Redline.make_mode; without it the ordinary RedlineMode runs. Hub page Arcade, bests in the save ("arcade"), lobby row
"Game". Balance: tools/redline/arcade.tscn. Pictures: key_art.gd --arcade, moments g25 (gate) / d18 (drift).
LAN scenario "arcade" (LAN_GAME=knockout|speed_trap|drift_attack).
LAN basic was flaky (6-24 snapshots/s in the first seconds, 2.0.4 too): ENet throttled after the loading pause. Fixed with
throttle_configure in Net._on_peer_connected; 30/s in six runs of six. 890 tests, LAN basic/redline/arcade pass.
Next: more speed and graphics for REDLINE; ask the owner for a phone report.

## 2.0.6 (2026-12-23)
Owner (phone, 2.0.2): pick a car, go back, REDLINE home squashed. Cause: set_anchors_preset() on a node already in a page
that has a size keeps the old place by writing offsets of minus the page's width; the first page shown has size 0, so tests
and pictures (which open pages directly) never saw it. Same fault made the garage's car row 124 wide instead of 712.
Pass keep_offsets = true there. test_career_hub compares every page opened first with the same page on return.

## 2.0.7 (2026-12-23)
Owner (phone, 2.0.2): "left and right feel very heavy and doesn't turn at all". Measured with the real arrows: 58-69% of
the turning after 0.25 s, 17-25 deg/s at most; a simulated thumb (tools/redline/thumb_player.gd, thumb.tscn) hit walls all
the way round. Now ~99% after 0.25 s, 21-33 deg/s, cornering x1.25 for every car (RULES.cornering; rating_grip divided by
the same, so ratings stand). Shoved cars give way (grip_rate_shoved). test_physics_steering covers feel and whole laps.
Adaptive resolution: works without GPU timing and has a rescue floor of 0.5 under 48 FPS. Phone frame rate still unknown.
Next: 2.1.0, RIOT with REDLINE's map graphics and car models (owner: "make that the major 2.1 update").

## 2.1.0 (2026-12-23)
Owner: "Add the graphics of maps and models of cars which are in redline to riot. Make that the major 2.1 update". RIOT's
roster has REDLINE's 20 cars (data/cars.tres `specs`, KartVisual._load_shell wraps RedlineCarVisual, protocol tr-net-6).
Maps: YardFrame + RedlineWorld builders for the city maps, WildYard recipes (`const WILD` in each theme) for the nature maps;
three REDLINE worlds are maps now; Redline Cup with four circuits (existing layouts run in reverse). Budget: 230 draws /
280k triangles on MEDIUM for all circuits (test_render_budget). Shade was near black because ReflectionProbe's default
ambient mode lights it with its own dark capture: AMBIENT_DISABLED. Unused now: src/shaders/crowd.gdshader, five HDRIs.
Phone frame rate still unknown: the new maps need a phone report.
Updater: threaded HTTPRequest blocks on cancel (froze on Later), so the download is polled now; stall watchdog, size check,
plain-text notes; checked against the real 2.0.7 asset (195 MB, same hash).
Next: phone report on 2.1.0, then speed or more RIOT content depending on it.

## 2026-12-23 — 2.1.1: no way back after a race (owner, urgent)
- Cause: RedlineRewardsScreen needs 664 units of height with 7 rivals (745 in Arcade); a phone page has 600, so the
  buttons sat below the screen, and Back was off. Tests missed it: the headless window is SQUARE (1426x1426 units).
  Set `get_window().size` as well as `content_scale_size` in every layout test.
- Fix: the panels scroll, the buttons stay (rewards.gd, finish_card.gd); Back gesture leads home offline (both games);
  RIOT hides the touch controls under the results (hud.gd).
- tests/integration/test_finish_flow.gd finishes every mode at the phone's shape and taps its way home.
- RIOT's results fitted and worked before the fix too: its report could not be reproduced here. Ask the owner if it stays.

## 2026-12-23 — 2.2.0: Free Ride, three worlds, stunts, weather, music
- Owner's list (14:03Z, 14:06Z): beeps out / music in, RIOT silky, animations, walls slow you, stunts, start-up show,
  Free Ride, more maps, optimise, realism in rain, storm and fog. All in; see docs/release_notes/2.2.0.md.
- Free Ride builds the next world on a thread (world_ahead.gd). `breathe()` hands over one mesh per frame, or the drive
  stutters. Headless builds it on the main thread: the dummy renderer has no locks. Real check: tools/redline/thread_soak.tscn.
- RedlineKit computes shape arrays itself: reading surfaces back from the renderer stalls and fails off the main thread.
- RIOT's weapon models: src/combat/ordnance.gd. Every map in GreyboxArena.MAPS must host a cup race and have map_<id> art.
- At most two renders at once here (memory). Phone frame rate still unknown: ask for a phone report.

## 2026-12-23 — 2.2.1: button sounds
- Owner: "why is it a wood slab being hit on a wall, make it something ear soothing like a neon beep". SfxSynth._neon makes the
  five ui_* clips; test_audio pins them soft, short and tonal. "Remove the beep" (2.2) meant sounds during play, not the menus.

## 2026-12-23 — 2.2.2: the Free Ride freeze
- Owner: "Game crash btw" (screenshot: the light tunnel, RED MESA, world 5 of 6). Cause: RedlineWorldAhead joined its thread on
  the main thread. The renderer serves other threads only between main-thread frames, so each waited for the other, for good.
  It hit whenever the next world wasn't finished: entering a ring, passing one, leaving Free Ride. The old soak always let the
  build finish, so it never saw it. Never block the main thread on a thread that touches the engine: `await finish()/settle()`.
- New: tools/robot/robot.tscn, a robot player through every mode, map and weather (real renderer: xvfb-run; --rings=N for Free Ride).
- Next: owner's "a lot of bugs and crashes", "max optimization"; music redone as rock / heavy metal.

## 2026-12-23 — 2.2.3: heavy metal, stability, speed
- Owner: music "does not match the game theme at all", "Make it somewhat rock or heavy metal"; "Optimize the game and fix things".
- Music: tools/music/compose.py + metal.py (modelled guitars, amp, kick, snare; cymbals, toms, strings from FluidR3). Needs scipy
  (a venv is fine). About 7 min for all 22 with --jobs 3. Nobody here can hear it: measured only. Ask the owner how it sounds.
- Stutters: a StandardMaterial3D's shader is thrown away with its last material, so per-shot materials rebuilt it each burst.
  FxLooks keeps them; WarmUp draws hidden looks once. PIPELINE_COMPILATIONS_DRAW counts what is left.
- BlackBox/ErrorTrail/RunStats feed the phone report ("Match", "Stopped by itself", "Error"). Checked by killing a race.
- Phone frame rate in a race is still unknown: the next phone report will say.

## 2026-12-23 — 2.3.0: rain, race moves, stunts, looks
- Owner (19:32Z): rain "unbearable", optimise, more stunts with slight slow motion, race like Asphalt 9 "same mechanism", hyper realism,
  "way better than asphalt 9 legends in terms of graphics", ship 2.3. Mechanics researched from guides (it can't be played here); names,
  code and art are our own.
- Protocol tr-net-8: 2.3 doesn't play over Wi-Fi with 2.2.x.
- Grass: one triangle per blade, MultiMesh per 110 m square, no see-through pixels, coloured by the ground's own sums, shrinks with distance.
- A Callable that captures `self`, stored on a RefCounted, is a cycle: worlds leaked until `_verge` was cleared. test_grass checks all worlds.
- Contrast after AgX crushes everything under 10/255: roads in the shade need `road_bounce` where the sky is dark (Red Mesa).
- The robot hangs on quit under xvfb (swapchain teardown); 2.2.3 does too. Not the game.
- Next: phone report with 2.3.0 (frame rate in a race is still unknown).

## 2026-12-23 — 2.4.0: Wreck Run, bamboo, skies
- Owner (20:24Z): "keep working the entire night, keep building and improving the game, add new features and maximize realism even more".
- Protocol tr-net-9 (a 2.3 phone doesn't know Wreck Run).
- Grass: one clump in eight poked through a barrier in 2.3 (a clump is 2.6 m wide, only its middle was checked).
- Sky: the panoramas have their own sun; don't draw another at the light's direction.
- Next: road traffic for REDLINE (2.5).

## 2026-12-24 — 2.5.0: road traffic
- RedlineCivilians: a car's place follows from the seed and the race clock alone, so nothing is sent but the clock, hits and returns
  ("civ_clock", "civ_hit", "civ_back"). Protocol tr-net-10. Rules in data/redline/civilians.tres; models tools/blender/civilians.py.
- RedlineCivilianView: MultiMesh near/far/shadow per kind; empty layers are off, each is drawn once unseen at the start.
- A new Camera3D's get_camera_transform() reports its old place until the next frame when physics interpolation is on (tests).
- LAN arcade scenario is only for games that end: Free Ride runs into the deadline.

## 2026-12-24 — 2.6.0: Blue Lights, Crown City facades
- RedlineBlueLights: bots are patrol cars (kept in a set, a leaver's car never becomes one). Rules: data/redline/arcade/blue_lights.tres;
  driving: "Patrol" in driving.tres. Tune with tools/redline/arcade.tscn. Protocol tr-net-11.
- Blockers slower than bust_speed caught clean drivers: patrol_crawl must stay above it. A unit idle out of reach is sent again.
- Visibility ranges without fade: the margin is hysteresis, so something that APPEARS inside it shows neither level. Use visibility_parent.
- show_shot: --shots=patrol@<m> --arcade=blue_lights.

## 2026-12-24 — 2.7.0: marks of the race
- RedlineWear (src/redline/cars/wear.gd) keeps 4 dents, 2 scrapes and the dirt; wear.gdshaderinc bends paint, trim and glass alike through
  instance uniforms 7-11. Tuning: "Wear" in cars/car_visual_rules.gd. Dirt colour per world: road_dirt in worlds/*.tres (shader global).
- Looks only, each phone works it out from the hits it sees: nothing new on the wire (still tr-net-11, plays with 2.6).
- masonry.gdshader (stone_mat) for RedlineKit meshes; colour between the blocks: `mortar` in the world look.
- show_shot: --shots=worn@<m>.

## 2026-12-24 — 2.8.0: cover, fuel drums, fire
- CoverKit (src/arena/cover_kit.gd) sculpts the cover of eight arenas, one shared material per map (cover.gdshader). Its size counts in the
  circuits' triangle budget too: scrap_alley is the tightest (test_render_budget). A layer of a stack needs a dark core or sky shows through.
- FuelDrums (src/combat/fuel_drums.gd, data/drums.tres): host decides, events "drum_blow"/"drum_ready". Lobby option "drums". Protocol tr-net-12.
- Bots first rammed 9 groups a minute; ram_reach must stay near touching distance (1.55 m), or brushing past sets them off.
- Fireball (src/fx/fireball.gd): one mesh, one draw per blast. Pictures: tools/screenshot/blast_view.tscn.
- LAN "smash" compares which drums went off on all three peers.

## 2026-12-24 — 2.9.0: time of day, asphalt
- RedlineTime (src/redline/world/time_of_day.gd, data/redline/times/*.tres) turns a world's look into day, sunset or night; "own" leaves it alone.
  Looks only, so still tr-net-12. A world built ahead for another hour is thrown away. Night geometry may not use extra `rng` calls (layouts stay).
- RedlineWorld: sunlight(), night_glow() (road light where no lamp reaches), own_lamps(), lamp_glow(). RIOT's yards borrow this scenery with no
  RedlineTrack (`t` is null): take the sun from `look`, never from `t._moon`.
- road.gdshader: `asphalt` is the road's own mean colour per world, `lamps` how strongly it takes the baked lamp light (road_lamps; 1 on neon).
- test_track_budget also measures every circuit at night on MEDIUM (worst: sakura 215 draws, 298k triangles).
- KNOWN, not fixed: quitting within ~10 frames of leaving a REDLINE race can hang the engine's shutdown (main thread waits in the worker pool while
  all workers sleep). Also in 2.8.0 (2 of 8). Never seen after a pause (8 of 8), from the page alone or from the race alone (24 of 24). Not the
  sound jobs: collecting them did not change it. Only the robot quits that fast; it now rests 3 s first.

## 2026-12-24 — 2.10.0: time trial, rock, stone, lawn
- RedlineTimeTrial / RedlineGhostRun / RedlineGhostLap (src/redline/arcade/). `timed` in an arcade def: points are hundredths of a second and
  fewer are better (def.beats()). One file per circuit in user://ghosts_redline. Not in the LAN lobby (rivals_max 0), so still tr-net-12.
- Medals = the car's ideal lap times medal_pace. Measured with tools/redline/arcade.tscn --game=time_trial: a Hard rival is at about gold, Normal at silver.
- The local kart id is only known after mode.add_kart(): set things up for "my car" on the first host_tick.
- See-through car: ghost_depth.gdshader first (depth only, render_priority -1), then ghost.gdshader as next_pass, or its insides show.
- terrain.gdshader: big_rock, snow_holds, snow_drifts for far mountains. Mountain detail: peak_rings/peak_steps (RIOT's wild maps keep the light one,
  desert and scrapyard circuits are at the triangle budget).
- strip.gdshader: UV2.y below 0 = laid stone. The concrete picture is dark (5 % reflectance): tex_gain 9 by day, 3.6 at night.
- APK: imported assets were 0.2 MB over 165; the AO maps of asphalt_track and rusty_metal_02 are now 512 px like the others (164.0).
- show_shot: --shots=ghost@<m> --arcade=time_trial.

## 2026-12-24: 2.11.0, daily race and a realism step
- Daily race: src/redline/career/daily.gd (pure rules from the date), data/redline/daily.tres, page src/redline/ui/tab_daily.gd,
  progress in the save's "daily" block. Fixed prize plus bonus: a normal prize grows with the car's rating, and the car is lent.
  Changing daily.tres, the car list or the track list changes the race of the day, so phones on different versions can differ.
- Realism: ball-lit crowns, car shaded under roofs (instance uniform 12), street light tinted by the paint, gallery arches,
  Red Mesa retinted, light_shaft.gdshader for the jungle. MultiMesh copies with a mirrored basis are drawn inside out:
  RedlineWorld.scatter asserts none. force_lambert_over_burley is on everywhere so desktop pictures match the phone.
- Checks: full suite 1084/1084; LAN basic 18, redline 41, arcade 34 ok; soak 6 REDLINE and 14 RIOT plays without errors.
- Next: Crown City's empty white plaza, Sakura's dark hillsides; phone frame rate still unmeasured (needs a phone report).

## 2026-12-24: 2.12.0, liveries
- Look keys "livery", "second", "finish": rules in src/redline/cars/livery.gd + data/redline/liveries.tres, put on by
  RedlineMaterials.dress, drawn by paint.gdshader (livery 4..8). Saved in the save's "styles". RedlineLivery must not refer to
  RedlineMaterials: Prefs loads it and that is a cycle. Older phones ignore the new keys, so the protocol stays tr-net-12.
- Crown City tunnel front (stone_front in neon_bay.gd), terrain.gdshader `moss` for Sakura.
- Tried and dropped: small cherry crowns as azalea bushes on the slopes; they read as floating blobs.
- Pictures: tools/screenshot/redline_showroom.tscn -- --car=<id> --liveries --paint= --second=
- Checks: full suite 1089/1089; LAN basic 18, redline 41, arcade 34 ok; soak 6 races and 8 arcade games without errors.

## 2026-12-24: 2.13.0, race replays
- src/redline/replay.gd (RedlineReplay, child of MatchSession): writes every car down 20 times a second plus tricks, wrecks,
  nitro, hit traffic and rain; plays it on the same cars in remote mode (RedlineCar.set_shown, set_down). Controls:
  src/redline/ui/replay_view.gd. Offline only, not in Free Ride.
- While it plays MatchSession.muted stops emit_event: cars' signals would otherwise reach the finished race again (a trick
  shown called itself until the stack ran out). A Screen made in code needs set_anchors_and_offsets_preset.
- Neon City searchlights use light_shaft.gdshader with `lamp` 1. A solo finish card already hid "of 1"; now tested.
- Pictures: tools/redline/replay_shot.tscn -- --track= --game= --secs= --dir=
- Checks: full suite 1095/1095; LAN basic 18, redline 41, arcade 34 ok; soak arcade and riot without script errors.
- Next: Neon Bay's street-level shops look flat from the TV cameras.

## 2026-12-24: 2.13.1, RIOT closes when tapped (owner), stability and speed
- Owner: "game crashing as soon as i click on riot". NOT reproduced here: shipped pack with release and debug engines,
  1 MB / 512 KB / 256 KB stacks, every car and preset under Vulkan validation, 120 random in-and-out rounds, all clean.
- Best suspect (unproven): RIOT-built cars read their whole model back from the GPU (`surface_get_arrays`) to stand the
  gun on the roof; only RIOT's home did so, REDLINE's never. No code a player runs reads a mesh back now
  (tests/unit/test_mesh_readback.gd scans src/ for it). `tools/models/bake_far.tscn` bakes far cars, far guns, gun and
  patrol-lamp positions and the scrapyard's cars: run it after a car or gun model changes. `MeshJoin` joins primitives on the CPU.
- Desktop timing: RIOT home ~407 -> ~355 ms, a rival kart ~32 -> ~8 ms (software renderer; a phone will differ).
- If the last stop was on RIOT's home (`BlackBox.died_on`), it opens with a still picture until the next build.
- The phone report adds Android's exit reasons and the native crash trace (`ExitReason`); untested on a real phone.
- Next: the owner's phone report if it still closes. Then 2.14 (Neon Bay shop fronts, one new feature).

## 2026-12-24: 2.14.0, graphics brief, effects 1-4 of 12 (owner)
- The owner's brief, state per effect, measuring and decisions: GRAPHICS_PROGRESS.md. **Stops after 4, 8 and 12 for the owner's go-ahead.**
- Done: ACES film tone, packed roughness maps + shared surface shader, normal maps, sun shadows + baked shade on REDLINE's roads.
- Tools: res://tools/gfx/compare.tscn (same view, effect off/on), res://tools/gfx/bake_sun.tscn (run after moving scenery on a
  circuit), Settings > Speed test > effect costs (src/main/effect_cost.gd).
- After changing tyre or car textures run tools/models/bake_far.tscn: far cars carry the texture's mean colour.
- **Freeze found:** with an empty shader store and 4 workers the game stood still for good after tapping RIOT, every time (engine bug
  godotengine/godot#123060, fixed in 4.8). Never with 6 or more workers, and the 2.13.1 code passed under phone-like conditions, so it
  is probably not the owner's crash. Now every shader is compiled once after an update, in an order that can't lock up
  (src/gfx/shader_prep.gd, page src/ui/prep_page.tscn, list data/shader_deck.tres).
- After adding or changing a material: scripts/build_shader_deck.sh (the robot plays both games on every preset without a picture),
  then scripts/check_shaders.sh (real renderer: nothing new may be compiled after a first start).
- Never `preload` a model in a script: it is read, and its shaders compiled, when the app starts (found with WORKERS=2, a unit test guards it).
- Setting the sun shadow's filter throws every pipeline away in 4.7.2, even with the same value: only `GraphicsSettings._filter_shadows`
  may do it, and never in a race. `ShaderKeep` holds one material of every look, so a match's pipelines outlive it.
- Home-made models (tools/models/build_models.gd) have true normals now; containers are pressed steel; Scrap Kart has a real wheel.
- A `Packed*Array` export with a default is empty in an exported build: the new shader list had one, and the page with the bar would have
  waited for good on the phone. The suite caught it; the page now also goes on by itself after 10 s without progress.
- **Published 2.14.0 on 2026-12-25 (code 129, APK 197.7 MB of 200).** Suite 1167 passed, 0 failed; LAN basic, redline, arcade pass; 48 long
  matches without an error; the APK's own files start both games and a match.
- The owner said to keep working past the stop (2026-12-24, 21:02 UTC: "Keep working even after this finishes alr, I'm going to bed").
  The phone check (PHONE-2140) and RIOT's crash (2.13.1) still wait for the owner's word or a phone report.
- Seen on the way, for later: the first battle runs on behind the "How to play" card, so a new player can be smashed while reading.
- Effect 6 done (2026-12-25): one baked noise picture for both games; it also ended the tiling of the grounds. The 165 MB asset budget held by
  halving two pictures of a bench's small parts, not by raising it.
- Effect 7 done (2026-12-25): the screen glow runs on dark maps only (Mobile cuts light off at 2.0, white in the sun is there too); lamps, crates and
  shields carry their own soft light (`Halo`), one draw per car. Lamp colours that must stay readable keep their strongest channel near 1.3: ACES
  turns brighter ones white. Two shaders may not share a file name in one deck listing by eye: `lamp_halo.gdshader` is the cars', `redline/halo.gdshader` the streets'.
- Effect 8 done (2026-12-25): rim light (`EdgeLight`, "edge" in the code), pickups in one shader (`PickupLook`), RIOT's own car paint in one shader
  (`CarPaint`). The first battle waits for "Let's go" (`Hud.holds_match`).
- tools/fix_texture_imports.py had squeezed the noise picture after its tests had passed: run the suite after that tool, not before.
- Seen for effect 9: the harbor's fog cards end in a hard line where they meet the ground; no other map has any.
- 2.15.0 (code 130, effects 5-8): whole suite, scripts/check_shaders.sh, LAN basic/redline/arcade/smash and 28 soak plays pass; both games opened from
  the APK's own files. That run showed the warm-up fireball frozen behind the "How to play" card (its shader ignores scale): now tiny, and the
  warm-up runs on while a match is held. APK 198.1 of 200 MB: effects 9-12 must not add files.
- Effect 9 (fog look) done: `Mist`, `SunBeams`, tools/gfx/find_beams.tscn. After a switch the engine draws leaves without their backlight for some frames: compare.gd now waits 24.
- Effect 10 (sun through leaves, skin) done: `SoftLight`, leaf.gdshaderinc. The shader deck is rebuilt once after effect 12: until then test_shader_prep fails on purpose.
- Effect 11 (caustics, Underwater map only) done: `WaterLight`, caustics.gdshader. Next: effect 12, then one deck build, full checks, 2.16.0.
- Effect 12 (planar reflection) done: `FlatMirror`, flat.gdshaderinc, render layer 12 is its own. All twelve effects are in. Next: one deck build, full checks, 2.16.0.

## 2026-12-25: 2.16.0, all twelve effects in; RIOT's crash, second round
- Phone reports of 2.14.0 and 2.15.0: "Stopped by itself: in main_menu, first pictures". REDLINE runs well (60 fps, few stutters). Cause still unknown.
- Our own mistake: every new build tried the full page again. Now `BlackBox.care(page)`: FULL, PLAIN (still picture), BARE (words and buttons),
  kept across builds until `RECIPES` says the page is drawn another way. **Raise RECIPES["main_menu"] only with a proven cause.**
- "Android says" was always empty: `list.call("get", i)` runs Godot's own Object.get in a release build. Now `toArray()`. Never call a Java
  method by a name Godot's Object has (get, set, call, ...).
- Suspects by comparison with REDLINE's hall, which works on that phone: four-step sun shadow in the menu, sky drawn with a 128 radiance picture,
  triplanar floor, sparks; or Qualcomm's compiler itself (other projects: crashes in libllvm-glnext with parallel compiles or odd shaders).
- `DisplayRate.vote_mode`: the window names preferredDisplayModeId (the surface votes were ignored: "phone kept 60 Hz").
- In phone reports before 2.16 "logic" and "physics" are the slowest frame and tick of each second, not the usual cost.
- Next (owner, 2026-12-25): 2.17 maximises the graphics; the 200 MB limit is lifted ("I don't mind if the file size increases and goes upto gigabytes").

## 2026-12-25: 2.17.0, larger files for sharper graphics
- Owner: "Then next update is the maximizing graphics by increasing file size and utilising the more given space".
- Texture files are named without a resolution (`<slug>_<map>.jpg`); `assets/manifest.json` says how sharp each is (2K, four maps 4K).
- 8K skies are NOT in git: `scripts/init.sh --skies` fetches and imports them (about 20 minutes once); export.sh refuses without them.
  Without them the game shows the 2K skies, which still light every scene (reflections come from the small one).
- `Updater`: a download goes on from `<file>.part`. HTTPRequest deletes its file when the line breaks, so the file is renamed while it is written.
- `butte()` (red_mesa.gd, also RIOT's Desert) carves its towers; terrain.gdshader multiplies by COLOR.r (white where a mesh has none).
- Next ideas, all within the 60 fps budgets: the grandstand crowd (looks like toys), cacti, Neon Bay's shop fronts.
- Found by the shader tour running out of memory: `YardFrame` and its world held each other, so every RIOT map played stayed in memory (since 2.1).
  Broken in the arena's tree_exiting; tests/integration/test_map_let_go.gd. `robot.tscn -- --held` lists pictures still held after each match.
- The software renderer itself takes 13.5 GB over seven RIOT maps at HIGH: run `riot:7-10` and `riot:10-14` apart.

## 2026-12-25: 2.17.1, RIOT's crash, third round
- Owner on 2.17.0: RIOT still closes the game at once, "the report resets whenever game closes". On that build the phone should have opened the still picture
  already (by its own notes), so the 3D scene is not the (only) cause. Settings opens there from the same launch page: Transition, Screen, UiKit's
  cards, buttons and lists and the launch page's end are cleared. Left as suspects, all only on RIOT's home: driver name (letters from the phone's
  own fonts), profile picture, picture tiles, Picker (clipped drawing), what main_menu.gd preloads.
- Not another repair of that page: `BlackBox.stand_in` leads to `src/ui/riot_simple.tscn`, which shares nothing with main_menu.gd. Adreno 829 gets it
  even without notes (`CLOSES_ON`: take it out once the cause is proven). "Try the usual page" = one full try (`BlackBox.trying`, `held`).
- `CrashCard` on the next start shows Android's record; `BlackBox.deaths` keeps it. On a careful phone the fonts don't look letters up in the system's.
- Next: the owner's copied report names the crashing library. Fix the real page from that, then raise RECIPES.

## 2026-12-27: 2.18.0 (graphics brief 2, effects 1 and 2)
- Instanced roadsides and full PBR texture sets in both games. Details: GRAPHICS_PROGRESS.md.
- Checks: suite 1275 passed, 0 failed; LAN basic 18, smash 17, redline 41 ok; check_shaders: nothing new to compile;
  both games started from the APK's own files.
- Found by the suite: one clump of grass hung over a crest, because the verge's mesh is straight between rows (`drawn()`).
- Not known: frame times on the phone (PHONE-2180), and the cause of RIOT's crash (the phone's report is still missing).
- Next: STOP. Brief 2's effect 3 only after the owner's word. Order of both briefs: GRAPHICS_PROGRESS.md.

## 2026-12-27: 2.18.1, RIOT's crash solved (2.13 to 2.18.0)
- The owner's report had Android's stack. Godot publishes debug symbols per version (Godot_native_debug_symbols…template_release.android.zip, same
  build ID); llvm-symbolizer gave: script -> script -> Array.get(int) on an array that isn't there. "VkThread" = the thread scripts run on, not graphics.
- Cause: `RaceMode.cups()` listed data/cups with DirAccess; in the APK the files are `x.tres.remap`, so no cups. DailyChallenge.pick() then took
  `pair[0]` of nothing. Debug engine: an error message. Release engine: the process ends. Only with "Daily" remembered, so clean starts never showed it.
- Same fault: Race's cup list and the lobby's event list were empty on phones. Now `RaceMode.track_ids()/cups()` use ResourceLoader.list_directory.
- `scripts/check_release.sh` (now part of publish_apk.sh) plays the APK on the release template. All earlier APK checks used the editor engine.
- `RECIPES.main_menu` = 2 and CLOSES_ON is gone: the owner's phone gets the usual page back. riot_simple stays for phones that close there again.
- The three repairs before (still picture, bare page, simple page) treated the wrong cause.
- Open: REDLINE Neon Bay in a storm on RTX UNLOCKED: 53 FPS, slowest 1% 23, 17 stutters (first match after the update); clear: 60, 37, 1 stutter.
