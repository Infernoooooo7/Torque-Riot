# TORQUE RIOT — Specification

Version 1.0 (2026-12-12). Source brief: the original Claude Code prompt, adapted for the
owner's answers in the planning session. Where this spec differs from the brief, the
difference is marked **[Android]** and logged in DECISIONS.md. Feature-level acceptance
criteria live in `features.json`; this document is the product and technical reference.

---

## 1. Vision

A fast, readable 2–8 player **LAN kart-battle brawler for Android phones** with a
realistic look, set in a rain-slick harbor container yard at night: wet asphalt with
puddle reflections, sodium floodlights, stacked shipping containers, gantry cranes,
drifting fog. Karts are scrap-built (welded plates, exposed engines, headlights).

- **Feel:** instantly learnable (drive + one Fire button + Drift + Rear modifier),
  3-minute rounds, fast respawns, big juicy hits, constant comebacks.
- **Originality:** inspired by arena kart battlers, but no names, art, UI or weapon list
  copied from any existing game. All names below are original and fixed.
- **Core loop:** drive → grab a Scrap Crate (random weapon, rarity-weighted) → hit rivals
  → score → get smashed → 3 s respawn with 2 s spawn shield → repeat.
- **Damage model:** every kart has a 2-plate HULL. First hit knocks off a visible armor
  plate (cosmetic debris, client-side only) + knockback; second hit = SMASH (elimination,
  +1 point to attacker). Plates restore on respawn. Lobby option **Glass Hull** = 1-hit.

### Goals
- Plays great on one Android flagship phone held in landscape, with touch controls.
- LAN play between phones (and the dev laptop) on the same Wi-Fi or phone hotspot.
- Every mechanic verifiable by automated, input-driven headless tests.

### Non-goals
- Online/internet play, matchmaking, NAT punch-through, accounts, monetization.
- iOS, Windows, Linux release builds **[Android]** (Linux headless is used only for tests
  and the `--server` host; the laptop runs the project from the Godot editor for dev).
- Rollback, lockstep, lag-compensation rewind, delta compression.

### Anti-goals (failure even if it "works")
- Copied names/art/UI/weapon lists from an existing game.
- Effects that hide hazards; unreadable HUD at phone size.
- Tests that pass on a game that ignores input.
- Any asset in the repo without a license ledger entry.

---

## 2. Platform and tech stack (fixed)

| Item | Choice |
|---|---|
| Engine | Godot **4.7.2-stable**, GDScript only (static typing everywhere) |
| Renderer | **Mobile** (Vulkan) **[Android]**; ETC2/ASTC texture import enabled |
| Physics | Jolt (`physics/3d/physics_engine="Jolt Physics"`, asserted by a test) |
| Physics tick | 60 Hz (`physics/common/physics_ticks_per_second=60`) |
| Networking | High-level multiplayer, `ENetMultiplayerPeer`, host-authoritative listen server (host = peer 1) |
| Dedicated host | Same project with `--server` CLI flag, headless (Linux, tests) |
| Discovery | UDP broadcast beacon via `PacketPeerUDP` + always-visible Join by IP |
| Ship target | **Android arm64 APK** (min SDK per Godot 4.7 default), landscape (sensor) **[Android]** |
| Dev target | Godot editor on the owner's Windows laptop (RTX 4050) for Play-in-editor and laptop-side LAN host |
| Performance baseline | **MEDIUM: phone hosting 8 karts (itself + 7 bots), avg ≥ 58 fps and p99 frame ≤ 20 ms on the owner's OnePlus 15R** **[Android]** |
| CLI | `godot --headless --import`, `--script` test runner, `--export-release "Android"` |

Android permissions: `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`,
`CHANGE_WIFI_MULTICAST_STATE`, `VIBRATE`. Keep screen on during matches.

---

## 3. Kart controller (arcade, not sim)

- No `VehicleBody3D`. Custom arcade controller in `_physics_process` at the fixed 60 Hz
  tick; nothing frame-rate dependent; velocities clamped.
- **Default approach:** sphere `RigidBody3D` ("kart on a ball") driven by forces. The
  visual kart is a separate `Node3D` that follows the sphere, raycasts down and slerps to
  the ground normal; yaw from steering scaled by speed. Extra gravity 2–3x.
- **Seam test:** drive straight across a grid of separate floor meshes; assert vertical
  jitter below a threshold. If the sphere bumps on seams under Jolt and cannot be fixed,
  switch to a raycast-suspension `RigidBody3D` (4 rays, spring/damper, lateral grip
  force) and record why in DECISIONS.md.
- **Drift:** hold Drift while steering above min speed; drift direction locks to the
  initial steer sign; lower lateral grip; visual yaw offset 15–30°; charge tiers at
  ~0.8 / 1.6 / 2.4 s with colored sparks; release = boost of that tier (raise max speed +
  forward impulse for 0.5–1.5 s). Boost pads reuse the same boost function.
- **Knockback:** explicit host-side impulse event
  `(victim - attacker).normalized() * k + up * k_up`, plus optional 0.5 s spin/stun.
  Never rely only on emergent bounces.
- **Tuning:** all values in `res://data/kart_tuning.tres` (max_speed, accel curve,
  reverse speed, turn-rate-vs-speed curve, extra_gravity, drag, grip, drift grip, air
  control, align speed, boost tiers).
- **Camera:** third-person chase cam slightly above/behind, spring arm (no clipping
  through containers), speed-based FOV kick, look-back button.

### Input model
All gameplay reads an **InputFrame** `{seq, tick, throttle[-1..1], steer[-1..1], drift,
fire, rear_modifier, look_back}`. Sources produce InputFrames: touch HUD, keyboard,
gamepad, bot driver, test scripts. Tests drive the game only through InputFrames or
simulated input actions.

### Touch controls **[Android]**
- Left thumb: floating virtual stick (x = steer, y = throttle/brake-reverse).
- Right side: **Fire** (large), **Drift** (hold), **Rear** (toggle; lit when on — next
  Fire uses the rear/defensive mode, then resets unless "Rear: hold" option chosen),
  **Look back** (small).
- Layout editor in settings: move/resize each control, opacity, left-handed mirror.
- All touch targets ≥ 48 dp; HUD respects display safe area (notches).
- Bluetooth gamepad: basic mapping supported; keyboard mapping kept for laptop dev.
- Haptics via `Input.vibrate_handheld` (hits, smashes, drift tier-up), with intensity
  setting (0 = off).

---

## 4. Combat content (original names — keep them)

Weapons come from **Scrap Crates** (respawn 12 s — owner decision 2026-12-14 after play-testing on the bigger yard; was 5 s, before that ~10 s; rarity-weighted, seeded RNG on host). Empty-handed, Fire shoots the always-loaded **Scrap Pistol** (owner decision: kept; lobby toggle, on by default; 3 hits = 1 plate).
Every weapon has **Flip-Fire**: Fire = forward use; Rear + Fire = rear/defensive use.

| # | Weapon | Forward | Rear |
|---|---|---|---|
| 1 | Rivet Spitter | rapid forward burst (hitscan-ish cone) | short suppressing spray behind |
| 2 | Flare Rocket | straight projectile, small splash | decoy flare diverting homing/aimed shots for 2 s |
| 3 | Mortar Pod | 3 arcing shells | dropped as 3 proximity mines |
| 4 | Slick Can | lobbed oil patch ahead | oil dropped behind |
| 5 | Tar Lobber | tar patch (slow zone) ahead | tar dropped behind |
| 6 | Magnet Pulse | 3 s vortex ahead pulling karts + projectiles, then pops with knockback | vortex dropped behind |
| 7 | Tick Charge | thrown ahead; sticks to the first kart hit: timer bomb (6 s), passes on ramming, explodes = smash on holder | *(my call)* dropped behind as a sticky trap; first kart to touch it becomes the holder |
| 8 | Bulwark Plate | 5 s shield; ramming while shielded smashes | rear-only shield that also reflects one projectile |
| 9 | Overdrive Cell | instant tier-3 boost | brake-dash sideways dodge (+ leaves a boost strip, see §5.4) |
| 10 | Bait Crate | *(my call)* fake Scrap Crate lobbed ahead; explodes on pickup | fake crate dropped behind |

- Big threats (Mortar, Magnet, Tick Charge) are **telegraphed**: pulsing ground decals +
  audio cues. Spawn shield 2 s after respawn.
- Weapon data in `res://data/weapons/*.tres` (rarity weight, ammo, cooldown, speeds,
  radii, damage = plates removed).

---

## 5. Signature mechanics

1. **WRECK ECHO** — after being smashed you control a translucent ghost kart for 3 s
   (during the respawn wait); touching your killer steals 1 point from them. Max one
   ghost-steal per death.
2. **BOUNTY CROWN** — the current score leader wears a crown (visible on minimap);
   smashing them gives +2 instead of +1. Crown moves instantly on lead change; ties = no
   crown.
3. **FLIP-FIRE** — every pickup has a forward and a rear/defensive use (§4).
4. **SURFACE SHOTS** — oil (low grip), tar (slow), boost strips (Overdrive rear use or
   arena pads) persist 8 s as decals + friction/speed zones. Host owns zone lifetime;
   clients render decals.
5. **HARBOR SHIFTS** — every 45 s a random arena event, announced 5 s ahead with HUD
   banner + audio: **Fog Bank** (reduced visibility), **Rain Squall** (lower grip, rain
   particles, wetter surfaces), **Crane Drop** (marked crush zones, container falls,
   smashes karts inside), **Blackout** (floodlights off 12 s; only headlights / muzzle
   flashes light the arena). Lobby toggle for each. Each Shift reverts its changes.

---

## 6. Modes

Shared arena + weapons; modes differ in scoring rules (`src/modes/`, data in
`res://data/modes/*.tres`).

- **MVP:** Scrap Brawl (FFA, 3 min, most smashes), Crew Brawl (2–4 teams, friendly fire
  off, team colors, team score = sum of members), Beacon Hold (each player has a personal
  countdown, default 60 s, that ticks down only while holding the glowing beacon; holder is
  15% slower and marked; any hit drops it; first to zero wins, else lowest remaining at time-up).
- **Signature mechanics per mode (builder's call):** Wreck Echo steal and Bounty Crown +2
  apply in Scrap Brawl and Crew Brawl (points go to the team). In Beacon Hold the crown marks
  the leader only (no bonus) and a ghost touching its killer knocks the beacon loose if the
  killer holds it.
- **Lives:** 0 = unlimited (default). With lives > 0, a kart out of lives spectates; the
  last kart/team standing wins early. Applies to every mode.
- **Player cap:** 8 karts total = host + clients + bots; a joining human replaces a bot.
- **Stretch (M6 if time):** Bolt Rush, Last Engine Running (3 lives then spectate),
  Upgrade Ladder, Tick Tock.
- **Race (0.12.0, owner request 2026-12-14):** laps of a circuit (`data/tracks/*.tres`, built by
  `RaceTrack` and dressed by any map theme) with weapons on. 3 s countdown (inputs held), weapons
  held 3 s more after GO; a lap counts only after every key gate; live positions; a smashed kart
  respawns at its last checkpoint after 2 s; race ends when all finish or 20 s after the winner;
  race points 10-8-6-5-4-3-2-1. Pistol needs 9 rivets per plate in races. Lobby: Race + Laps;
  menu: Practice Race. **Riot Cup (0.12.1):** Riot Ring @ Harbor, Canopy Run @ Jungle, Dune Sprint @
  Desert, Neon Hook @ Neon City (`data/cups/riot_cup.tres`); race points add up by driver name; the
  results show the Cup table and the host's Next race; after the last race, New cup. Practice Race
  runs the Cup; the lobby's Race event picks the Cup or one circuit.
  **Race guns (0.12.2, owner):** race crates (in pairs, 12 s respawn, first to reach takes it) drop
  guns by rarity: Pistol common 40%, Assault Rifle rare 27%, Shotgun epic 18%, Sniper legendary 10%,
  Rocket Launcher mythic 5%. A gun loads into the roof turret with its own ammo (15/30/6/5/3) and
  goes when empty. Damage is a share of a plate per round (pistol/rifle 0.22, shotgun 8 pellets x
  0.2, sniper a whole plate; rocket blast a plate, 4.5 m). Race minimap: you green, rivals white.
  Research and sources: `docs/research/race_mode.md`.
- **Lobby config:** time limit, score limit, lives, per-weapon toggles, per-Harbor-Shift
  toggles, Glass Hull, bot count.
- **Bots:** simple AI drivers (seek crate → seek target → fire when aligned; avoid
  edges) to fill empty slots and drive automated tests. Bots output InputFrames. For
  owner's single-laptop testing, bots + placeholder kart models fill lobbies.

---

## 7. Juice

Hitstop ~50 ms on hits (local only); screen shake ≤120 ms, low amplitude, attacker/victim
only; kart spin + knockback; big "SMASHED <name>!" popup; kill feed; audio ducking ~6 dB
for ~500 ms on smashes; pooled fast-decaying particles (sparks, smoke, debris, drift
wheel smoke, skid decals); haptics **[Android]** instead of controller rumble. Effects
never hide hazards. Shake and flash intensity sliders (accessibility).

---

## 8. Graphics **[Android]**

### 8.1 Principles
"Premium indie" look on a phone, using the **Mobile renderer**. Every effect is scalable
or off-able per preset. Forward+-only features are replaced with mobile-friendly
equivalents. The exact list of features the 4.7.2 Mobile renderer supports is verified
at the start of M5 and recorded in DECISIONS.md.

| Brief effect (Forward+) | Mobile replacement |
|---|---|
| SSR / planar-looking reflections | Reflection probes (box-projected) + wet shader with probe sampling + fake streak reflections of floodlights |
| SSAO / SSIL | Baked LightmapGI (with AO) + baked AO textures; SSAO only if supported and affordable |
| SDFGI | Baked LightmapGI |
| Volumetric fog / light shafts | Height fog + depth-faded fog-card particles + additive light-cone meshes |
| Screen-space refraction (magnet vortex, heat haze) | Cheap screen-texture distortion shader where supported, else sprite-based |
| Compositor motion blur / radial blur | Speed-line overlay (UI shader) only |

### 8.2 Presets (GraphicsSettings autoload, saved to `user://settings.cfg`, runtime-switchable + custom)
- **LOW** (mid-range phones): render scale 0.6, no dynamic shadows except own kart blob
  shadow, half particle budgets, no fog cards, 30 fps default cap.
- **MEDIUM** (baseline: 60 fps on the owner's flagship, 8 karts): render scale ~0.75,
  1 shadowed directional light (moon) with short distance, baked lightmaps, reflection
  probes, glow, MSAA 2x or FXAA, fog cards, full particle budget.
- **HIGH:** render scale ~0.85, headlight spotlights cast shadows for own kart, more
  fog cards, rain splashes, more probe updates.
- **ULTRA:** render scale 1.0, higher shadow resolution, extra shadowed floodlights,
  camera rain streaks on by default.
- Common to all: PBR materials (albedo/normal/roughness/AO), Poly Haven night HDRI for
  sky/ambient, DirectionalLight3D moonlight + Omni/Spot floodlights, AgX tonemap with
  tuned exposure, decals for puddles/oil/skids, kart headlights (SpotLight3D).
- FPS cap (30/60/120), battery saver toggle.

### 8.3 Art (detail in `docs/ART_DIRECTION.md`, written at M5)
Palette: sodium orange vs cold cyan moonlight, magenta team/neon accents. Color = meaning:
orange = danger, cyan = boost, green = pickup. Wet-world shader with wetness parameter
(rises during Rain Squall), puddle mask, animated ripple normals. Floodlight towers with
emissive fixtures; distant skyline/cranes as low-poly silhouettes with blinking aviation
lights; animated water (normal-scrolling shader); rain particles. Karts: PBR, emissive
lights, suspension bounce, wheel spin/steer, exhaust, sparks, visible plate damage,
boost flames, drift spark tiers. VFX: explosions (fireball + smoke + debris + ring +
light flash), muzzle flashes, trails, pulsing telegraph decals, shield bubble (fresnel).
Post: glow, color grading per Harbor Shift, vignette/chromatic aberration pulse on hits.
Camera: spring-arm chase, intro fly-over, slow-motion final-smash kill cam.

### 8.4 Optimization
LODs / visibility ranges, MultiMesh for repeated containers, occlusion culling, shader
baker / precompile to avoid stutter, particle pooling, light budgets per preset. **F3
overlay** (laptop) / **3-finger tap** (phone) shows FPS, frame time, draw calls.

### 8.5 Benchmark
`--benchmark` (laptop/CLI) and a hidden "Benchmark" entry in Settings (phone): fixed 60 s
bot match + camera path; writes `user://benchmarks/<preset>.json` {avg_fps, low1_fps,
frame_ms_p99, draw_calls_avg, device, preset} and shows results on screen.

---

## 9. UI, UX and audio

- `docs/UI_STYLE.md` first (M5): industrial-neon style, stencil/condensed display font +
  clean UI sans from Google Fonts (OFL, ledgered), color tokens, spacing scale, motion
  rules (150–250 ms ease-out, nothing bouncy on gameplay HUD), sound for every interaction.
- One Theme resource: `res://ui/theme.tres`. No per-control ad-hoc styling.
- Screens: animated title (arena background, slow orbit, rain), main menu, Host/Join
  (discovered hosts with ping + player count + Join by IP), lobby (player cards, ready,
  team picker, mode/rule config, bots), Garage (3D turntable: paint, decals, horn, driver
  name; cosmetic, saved to `user://`), Settings (graphics presets + advanced toggles,
  render scale, FPS cap; audio buses; touch layout editor; accessibility), Credits, Pause,
  Results (podium, awards "Most Smashes", "Best Revenge", "Crown Breaker", rematch).
- HUD: speedometer, held weapon icon with Flip-Fire hint, hull plates, score + timer,
  kill feed, minimap (crown + beacon markers), off-screen threat arrows, Harbor Shift
  banner with countdown, smash popups, ghost overlay for Wreck Echo, touch controls.
  Readable at 720p-equivalent phone sizes; UI scale setting.
- Navigation: touch-first; gamepad focus neighbors set as secondary **[Android]**.
- Accessibility: colorblind-safe team palettes, UI scale, shake + flash sliders, text
  captions for announcer callouts, hold-vs-toggle options (Drift, Rear).
- Audio autoload with buses Master, Music, SFX, UI, Announcer, Ambience; layered engine
  sound with RPM pitch, tire skid, drift whine, weapon/explosion sounds with pitch
  variation, 3D positional audio, rain/harbor ambience, adaptive music intensifying in the
  last 30 s. **Announcer = text-only callouts** (no TTS). All sources CC0/royalty-free,
  ledgered.

---

## 10. Netcode

- Ports (in `src/net/net_constants.gd`): game ENet UDP **47800**; discovery UDP **47801**.
- Host simulates at 60 Hz. Clients send an InputFrame every tick via
  `unreliable_ordered` RPC; host validates sender with
  `multiplayer.get_remote_sender_id()` and clamps values.
- Host sends **WorldSnapshot** at 30 Hz via `unreliable_ordered`: `{tick, per-kart
  position, rotation (quat), linear velocity, state flags, hull plates,
  last_processed_input_seq}` + active zones / projectile states not event-simulated.
  Stale snapshots (older tick) are dropped.
- **Reliable RPCs** only for discrete events: spawn/despawn, crate pickup, weapon fired
  (seed, origin, direction, tick — clients simulate predictable projectiles locally),
  hit, smash, score change, mode/round state, Harbor Shift announcements, chat/lobby.
- Remote karts: snapshot interpolation, ~100 ms buffer (configurable 50–150 ms), Hermite
  interpolation using position + velocity, slerp rotation, never extrapolate > 100 ms.
- Own kart: pure host authority in M2. In M3/M4, if driving feels floaty on LAN, add
  client prediction + reconciliation by input seq (snap, drop acked, replay rest, smooth
  small corrections). Decision recorded either way.
- `MultiplayerSynchronizer` only for slow state (names, colors, scores), never kart
  transforms.
- **Discovery:** host broadcasts a JSON beacon once per second to 255.255.255.255 AND
  each interface's subnet broadcast: `{game:"torque_riot", version, host_name, port,
  players, max_players, mode}`. Clients list hosts heard within the last 3 s; mismatched
  versions are ignored. Join by IP always visible. **[Android]** Some phones filter
  broadcast traffic; the Join screen shows the host's IP prominently so the other player
  can type it.
- **Primary play setup (owner): phone hotspot, like local party games.** One phone turns on its
  Wi-Fi hotspot, the others join that hotspot, and everyone plays on that local network; the host is
  usually the hotspot phone itself. Requirements: the host binds ENet on all interfaces; beacons go to
  255.255.255.255 and the /24 broadcast of every private LAN address (hotspot subnets such as
  192.168.x.0/24); clients enable broadcast on their discovery socket, which on Android takes the
  Wi-Fi multicast lock (CHANGE_WIFI_MULTICAST_STATE) so beacons aren't filtered; the lobby shows the
  host's private LAN IPs (hotspot range first, mobile-data/carrier addresses hidden) for Join by IP.
  No internet connection is needed.
- Handle: disconnect mid-match (kart removed or bot takes over), host quitting (clients
  return to menu with a message saying what happened), late join into lobby, max 8.
- `docs/LAN_TROUBLESHOOTING.md`: phone hotspot as the recommended setup, Wi-Fi client
  isolation (college/hotel), how to find your IP on Android and Windows, Windows firewall
  prompt (allow on Private) for the laptop host.

---

## 11. Assets and licensing

- Sources: Poly Haven API (HDRIs, textures, some models), ambientCG API v3 (PBR materials,
  decals), Kenney (Car Kit, Racing Kit; audio packs) downloaded from kenney.nl,
  Google Fonts via `raw.githubusercontent.com/google/fonts`. Quaternius skipped (host
  unreachable). **Hero models (scrap karts, gantry cranes, containers, floodlight towers)
  are built in-house** by scripts in `tools/models/` (headless Blender or Godot mesh
  generation → .glb with LODs), textured with Poly Haven/ambientCG PBR materials, and
  ledgered with license `original` (owner's choice). Descriptive User-Agent `TorqueRiot-assetfetch/1.0`; APIs only, no scraping.
- `tools/fetch_assets.py`: downloads by slug at chosen resolution (default 1K textures,
  2K hero assets), skips existing files, verifies size/md5 where given, writes ledger
  entries.
- `assets/licenses.json`: one entry per file/asset {path, source, url, author, license,
  date_fetched, modifications}. `CREDITS.md` generated from it and shown in-game.
- Allowed: CC0, MIT, OFL (fonts), royalty-free with recorded terms, `original` (made in this project). Forbidden: NC,
  unknown license, ripped/copyrighted. **A test fails if any file in `assets/` lacks a
  ledger entry.**
- APK size budget: ≤ 250 MB (1K textures default, ASTC compression).

---

## 12. Project structure

```
(repo root = Godot project)
  project.godot, export_presets.cfg, CLAUDE.md, SPEC.md, DECISIONS.md, features.json,
  claude-progress.md, MANUAL_TESTS.md, CREDITS.md, README.md
  scripts/   init.sh, run_tests.sh, run_lan_test.sh, export.sh, screenshot.sh
  tools/     fetch_assets.py, license_check.gd (+ _cli.gd), godot/ (gitignored binary)
  assets/    raw/(gitignored) models/ textures/ hdri/ audio/ fonts/ licenses.json
  data/      kart_tuning.tres, weapons/*.tres, modes/*.tres, graphics_presets.tres
  src/
    autoload/ Net.gd, Discovery.gd, GameState.gd, GraphicsSettings.gd, Audio.gd
    kart/     kart.tscn, kart_controller.gd, kart_visual.gd, kart_camera.gd, hull.gd
    input/    input_frame.gd, touch_controls.gd, local_input.gd   [Android]
    weapons/  base_weapon.gd, one script per weapon, projectiles/, zones/
    modes/    base_mode.gd, scrap_brawl.gd, crew_brawl.gd, beacon_hold.gd
    arena/    harbor_arena.tscn, greybox_arena.tscn, harbor_shifts.gd, crate_spawner.gd
    net/      net_constants.gd, snapshot.gd, interpolator.gd, prediction.gd
    ai/       bot_driver.gd
    ui/       main_menu, lobby, hud, settings, credits, results
  tests/     unit/, integration/, net/, run_tests.gd
  docs/      ART_DIRECTION.md, UI_STYLE.md, LAN_TROUBLESHOOTING.md, plans/, superpowers/specs/
  benchmarks/, screenshots/, builds/  (gitignored except committed reference screenshots)
```

---

## 13. Testing and verification

- Headless test runner `tests/run_tests.gd` (own minimal framework, no GUT): discovers
  `test_*.gd` under `tests/`, runs `test_*` methods, supports async (awaiting physics
  frames), prints per-test PASS/FAIL, exits non-zero on any failure. `scripts/run_tests.sh`
  wraps it.
- Tests drive the game **through input** (InputFrames / simulated actions), never by
  setting positions directly (setup of spawn positions is allowed).
- Networking verified with separate host + client processes on 127.0.0.1
  (`scripts/run_lan_test.sh`), not single-process logic only.
- Visual work: screenshots captured from a real rendered run. This container renders with
  Xvfb + software Vulkan (lavapipe) — enough to review composition and effects, not
  performance. Phone screenshots / FPS are **needs_manual_check** with steps in
  MANUAL_TESTS.md; only the owner flips those to `passes:true`.
- Android: `scripts/export.sh` builds a debug APK from M1 onward; the owner installs it.
- After each milestone, a fresh-context reviewer subagent checks correctness and
  acceptance gaps against SPEC.md and features.json; findings are fixed.

---

## 14. Milestones (one per session; each ends with tests green, features.json updated, progress notes, commit "M<n>: <summary>", push)

- **M0 — Scaffold & harness:** .gitignore; Godot project (Mobile renderer, Jolt, 60 Hz,
  ETC2/ASTC); CLAUDE.md etc.; init script; headless test runner; asset fetch + license
  ledger + license-check test; first HDRI + 2 PBR materials; Android SDK/JDK set up and
  an empty-scene debug APK exported.
- **M1 — Drivable kart in a greybox arena:** controller, drift/boost, chase cam, touch
  stick + buttons, keyboard + gamepad input map, tuning resource, Android APK for the
  owner to feel the driving.
- **M2 — LAN multiplayer:** host/join menu, discovery, Join by IP, up to 8 karts, input
  frames, snapshots, interpolation, disconnect handling, `--server`.
- **M3 — Combat core + Scrap Brawl:** crates, ≥6 weapons with Flip-Fire, hull, smash /
  respawn / shield, scoring, 3-min round, results, kill feed, juice, bots.
- **M4 — Signature mechanics + modes:** Wreck Echo, Bounty Crown, Surface Shots, Harbor
  Shifts, remaining weapons, Crew Brawl, Beacon Hold, lobby config, prediction if needed.
- **M5 — Realism pass:** harbor arena from Kenney/Poly Haven/ambientCG assets, PBR,
  HDRI, floodlights, wet shader, decals, particles, rain/fog, audio mix, presets,
  benchmark; ART_DIRECTION.md, UI_STYLE.md.
- **M6 — Polish & ship:** all menus, settings (graphics/audio/touch layout), credits,
  better bots, stretch modes if time, release APK, README, reviewer play-through.
