# REDLINE (2.0) — design and module contract

Owner's request (2026-12-22): "add a new game mode. Actual car race with different types of cars with
different types of car upgrades to improve the car ... render actual car models like Asphalt. Make the
racing experience more magnificent and extraordinary." Kart battle must keep working unchanged.

REDLINE is a separate mode in `src/redline/`, `data/redline/`, `assets/models/redline/`, `tests/redline/`.
It runs inside `MatchSession` (host-authoritative, LAN, bots) through a few `if redline()` hooks, and
reuses `RaceMode`'s laps, gates, order and finish.

## Look and feel targets
- Arcade racing at 200-400 km/h on wide, flowing roads: huge sense of speed, easy to drive with one
  thumb, long rewarding drifts, nitro always worth using, spectacular scenery every few seconds.
- Realistic light and materials, saturated grade, wet neon nights and golden sunsets. No cartoon look.
- **Original designs only.** No real car makes, model names, badges, or recognisable copies of a real
  car; no copies of Asphalt's cars, tracks, names, UI layout or music. Genre feel is fine.

## Units and frames
Metres, seconds, forward = -Z at heading 0, +X right, Y up. Cars are full size (about 4.2-4.8 m long,
1.8-2.05 m wide). Speeds in code are m/s; the HUD shows km/h (x 3.6).

## Budgets (phone: OnePlus 15R, Adreno 829, Mobile renderer; must hold 60 fps on MEDIUM, 120 aimed at)
- Car: LOD0 <= 45k triangles, <= 10 draws with every upgrade; LOD1 ~14k, <= 6 draws; LOD2 ~2.5k, 3 draws. .glb <= 2.5 MB.
  One more draw is effects: `Halo`, the light round its lamps with the tail-light ribbons inside it.
- Track in view: <= 220 draw calls and <= 450k triangles on MEDIUM; use MultiMesh, merged chunks and
  visibility ranges. No real-time lights per lamp: emissive + baked/fake pools; one shadowed sun/moon.
- The whole mode adds <= 45 MB to the APK (data/apk_budget.tres is raised only by the integrator).
- No per-frame allocation in hot paths; nothing scans every node.

## Shared data (done; change only with a note to the integrator)
- `RedlineCars`: `cars()`, `car(id)`, `sanitize_look()`, `LOOK_KEY`. A look = `{"car", "paint" (html), "levels"}`.
- `RedlineCarSpec` (.tres per car), `RedlineUpgradeRules` + `RedlineUpgrades` (`stats`, `cost`, `maxed`,
  `sanitize`), `RedlineStats` (the numbers physics uses), `Redline` (tracks, factories, `pending`).
- `Redline.pending` = settings for the next race: `{"track", "race_laps", "bots", "bot_difficulty",
  "weather", "seed", "redline_field": [looks for rivals], "event": id}`; the player's own car goes in
  `Redline.pending["player_look"]` (drive_test.gd puts it into the look).

## Modules, their files, and what others may rely on

### Car model (assets/models/redline/*.glb, tools/blender/, src/redline/redline_car_visual.gd)
One .glb per car, origin on the ground at the centre of the wheelbase, nose to -Z. Mesh nodes: `Body`,
`Body_LOD1`, `Body_LOD2` (wheels baked in), `Wheels`, `Wheels_LOD1` (all four wheels, tyres and brakes in one
mesh: `parts.gdshader` rolls and steers them), `Up_<Path><level>` (parts an upgrade adds). Marker nodes:
`Wheel_FL/FR/RL/RR` and `Brake_FL...` at the hubs, `Exhaust_0..n`, `Headlight_L/R`, `Taillight_L/R`, `Hood_Cam`,
`Driver_Cam`, `Nitro_0..n`. Surfaces: `paint`, `glass` and `parts` (everything else; each vertex carries its kind:
`RedlineMaterials.KINDS`). Draws per car with its contact shadow: 5 near, 4 at LOD1, 3 far, plus 1 per upgrade part
shown. Rivals leave LOD0 at 0.4 x the preset's `car_lod_distance` (14 m on MEDIUM); your own car never does.
`RedlineCarVisual extends KartVisual` keeps KartVisual's public API (setup, setup_preview, apply_look,
snap_to_kart, set_braking, is_local, car_index = spec.order) and adds:
`set_paint(Color)`, `set_upgrades(levels)` (visible parts: wing, splitter, wheels, exhaust),
`exhaust_points() -> Array[Node3D]`, `nitro_points()`, `headlight_points()`, `taillight_points()`, `hood_cam()`,
`driver_cam()`, `body_aabb()`, `wheel_radii()`, `wheel_turn()`, `draws(level)`.

### Car physics (src/redline/redline_car.gd, redline_camera.gd, data/redline/handling.tres)
`RedlineCar extends Kart`; public state: `spec, stats, nitro (0..1), nitro_active, gear, rpm (0..1),
slip, drift_dir, grounded, air_time`; signals `nitro_started`, `nitro_ended`, `landed(speed)`,
`wall_hit(speed)`, `car_hit(other, speed)`. Input: throttle, steer, `drift` = handbrake/drift button,
`fire` = nitro (2.3: a tap lights it, braking puts it out). Nitro fills by drifting, drafting, near misses, air and clean driving:
`add_nitro(amount, reason: StringName)` emits `nitro_gained(reason, amount)`.
2.3: `nitro_level` BURN, HOT (tapped again), SURGE (tapped again inside `nitro_mark()`), BLAST (full tank, two quick
taps); numbers in handling.tres `burn_*`. Hitting a car hard enough at a level wrecks it (`race_rules.gd` wreck_closing).
`stunt`: ramp rolls and spins, twisted ramps (`RedlineRamps.TWIST`) roll by themselves, STUNT_WHIRL on the ground.
A flight off a ramp follows the road's bend (`_fly_round`). `RedlineSlowMotion` slows time only when nobody else is
on the network. `RedlineCopilot` is Settings > Steering > Auto steer: the player only changes lanes.
All state others show on remote cars must survive the snapshot flags (F_BOOSTING = nitro).

### Track (src/redline/redline_track.gd + src/redline/world/, data/redline/tracks/, TrackPath)
`RedlineTrack extends RaceTrack`. `path: TrackPath` keeps its API but positions/dirs are 3D when the
def has `points3`; new: `path.up_at(i)`, `path.width_at(i)`, `path.bank_at(i)`. Collision: a smooth road
surface (layer 1) and barriers that slide cars along instead of stopping them.
`spawn grid`, `get_waypoints()`, `surface_at()`, `wall_gap()` keep working. Also:
`racing_line() -> PackedVector3Array` and `line_speed(i) -> float` (corner radius per sample, for rivals),
`tv_points()` for replay cameras, `in_tunnel(p) -> bool`.

### Rivals and rules (redline_driver.gd, redline_mode.gd, data/redline/rivals.tres)
`RedlineDriver.think(kart, tick) -> InputFrame` only; no cheating with physics. `RedlineMode` adds
results data: `result_for(kart_id) -> {"place", "time", "best_lap", "top_speed", "drift_m", "near_misses",
"air_s", "nitro_uses", "clean", "finished", "wall_hits", "resets"}` through events so clients have it too
(`top_speed` in **km/h**, `time` 0 when not finished; clients get {} until the car is home).

Events for HUD, effects and sound (`session.event_applied`): `car_launch` [id, m/s], `car_reset` [id, reason]
(out, stuck, flipped, air, wrong_way, asked), `car_ghost` [id, on], `wrong_way` [id, on], `race_result` [id, result].
Reset button: hold `InputFrame.rear_modifier` for 0.5 s. Pace check: `tools/redline/pace.tscn`.
On a client `MatchSession.net_view` (RedlineNetView) shows every car at one moment, a little ahead of the newest
snapshot; the player's own car is simulated there (`RedlineCar.predicted`, `remote` = false) and corrected by the
host, so it emits its own signals. Never decide anything from a client's car.

### Ordinary traffic (civilians.gd, civilian_rules.gd, world/civilian_view.gd, data/redline/civilians.tres)
- Blue Lights (`RedlineBlueLights`): `is_unit(id)`, `runners()`, `danger(id)` 0..1; events "arcade_heat" [n], "arcade_bust" [id, 0..1]. Patrol looks: `RedlineCarVisual.set_police`.
- `RedlineMode.civilians` is null without traffic. Setting `RedlineCivilians.KEY`: none | light | busy; arcade games use their own
  `traffic` field. `place(i, at)` gives a car's transform on every peer from the race clock; only the host decides hits.
- `RedlineCar.meet_civilian` reports a hit, `pass_close` a near miss. Rivals see the street through `RedlineDriver._see_street`.

### Career, garage, admin (src/redline/ui/, src/redline/career/, data/redline/events*.tres)
`RedlineProfile` (static, user://redline.cfg): `credits, owned, levels(car), paint(car), selected`,
`buy(car)`, `upgrade(car, path)`, `award(result) -> Dictionary`, `player_look()`. `RedlineAdmin`: owner
login; when signed in every car is owned and every upgrade is free. Hub scene
`res://src/redline/ui/hub.tscn` (event list, showroom, upgrades, admin).

### Show (redline_hud.gd, redline_touch.gd, redline_fx.gd, src/redline/hud/, fx/, audio/)
Everything you see and hear on top: HUD, thumbs, speed/nitro effects, engine/wind/tunnel sound, music,
start fly-by, finish sequence. Reads the state above, never changes it. Numbers: `data/redline/show.tres`.
- It uses, when they exist: `RedlineCar`'s signals and state, `visual.exhaust_points()`, nodes `Wheel_*`,
  `Brake_*`, `Taillight_R`; `arena.in_tunnel(p)`, `arena.tv_points()`, `surface_at`, `wall_gap`, `wetness`,
  `is_raining()`; `mode.result_for(id)`. Stand-ins cover whatever is missing.
- `RedlineHud`: `card_closed(result)` when the finish card is dismissed, then the rewards screen opens with
  `result` set. Offline, dismissing the card ends the race at once (`RaceMode.host_end()`).
- `RedlineSound.warm()`: call from menus; builds the clips in the background. Music is cached in user://.
- Session setting `redline_intro` = false: no fly-by (it adds `intro_s` to the host's countdown, only with a
  camera). `RedlineFxBudget` maps a graphics preset to effects.
- Renders: `SCENE=res://tools/redline/show_shot.tscn scripts/screenshot.sh tmp 9000 -- --mode=redline --touch
  --dpi=267 --size=1600x720 --shots=nitro,drift` (writes screenshots/redline/show_<shot>.png).

## Working rules for every module
- CLAUDE.md applies: static typing, tests first, tests drive cars through InputFrames, no magic numbers
  (tuning in `data/redline/`), licences for every asset, one UI theme, keep `features.json` honest.
- Stay inside your files. If you need a change elsewhere, make the smallest one and list it in the report.
- Tests go in `tests/redline/test_<module>_*.gd`. Run only those while working; the integrator runs the
  full suite. Every file of tests should finish in under a minute.
- Look at every render you make and fix what looks wrong before reporting.
