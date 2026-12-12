# M1 — Drivable Kart Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A sphere-based arcade kart driving in a greybox arena with drift/boost, chase cam, touch + keyboard +
gamepad input, all tuning in `data/kart_tuning.tres`, playable from an Android APK.

**Architecture:** Every input source produces an `InputFrame`; `KartController` consumes one frame per 60 Hz tick
and drives a `RigidBody3D` sphere with forces/impulses; `KartVisual` follows the sphere and aligns to the ground;
`KartCamera` is a spring-arm chase cam. Tests run with `--fixed-fps 60` so physics time is deterministic and faster
than real time.

**Tech Stack:** Godot 4.7.2 GDScript, Jolt.

**Spec:** SPEC.md §3, features M1-01..M1-17.

## Global Constraints
- Simulation only in `_physics_process` at 60 Hz; velocities clamped; no frame-rate-dependent logic.
- Every tunable in `KartTuning` (`data/kart_tuning.tres`); bindings in `data/input_bindings.tres`-free autoload table
  `src/input/controls.gd` (actions created at runtime so they're testable and rebindable later).
- Tests drive karts only through `InputFrame`s (spawn placement allowed).
- Drift tiers 0.8 / 1.6 / 2.4 s; drift visual yaw 15–30°; extra gravity 2–3x; boost 0.5–1.5 s by tier;
  `time_to_90 <= 3.0 s`; seam jitter threshold 0.02 m; touch targets >= 48 dp.

## Review Focus
1. Steering at standstill must not spin the kart in place (turn rate scales with speed) → test in Task 3.
2. Pressing drift while going straight or slow must not start a drift → M1-07 test.
3. Releasing drift before tier 1 gives no boost; boost pad during an active boost extends rather than stacks speed → Task 4 tests.
4. Kart flipped/airborne off a ramp must land upright (visual aligns, no NaN) → ramp test in Task 5.
5. Multi-touch: holding the stick while tapping Fire must keep both → touch test in Task 6.

---

### Task 1: InputFrame + Controls autoload
**Files:** `src/input/input_frame.gd` (`class_name InputFrame`), `src/input/controls.gd` (autoload `Controls`),
`src/input/local_input.gd` (`class_name LocalInput`), `tests/unit/test_input_map.gd`.
**Interfaces (produces):**
- `InputFrame`: `seq:int, tick:int, throttle:float, steer:float, drift:bool, fire:bool, rear_modifier:bool,
  look_back:bool`; `func clamped() -> InputFrame`; `func to_array() -> Array`; `static func from_array(a: Array) -> InputFrame`.
- `Controls.ACTIONS` (throttle, brake, steer_left, steer_right, drift, fire, rear, look_back); `Controls.ensure_actions()`.
- `LocalInput.sample(tick: int) -> InputFrame` merges keyboard/gamepad actions with an optional `TouchControls`.
- [ ] Tests: actions exist with ≥1 key and ≥1 joypad event each; `Input.action_press("throttle")` → sample throttle 1.0;
  steer_left+right cancel to 0; `from_array(to_array())` round-trips; `clamped()` clamps throttle/steer to [-1,1].
- [ ] Implement; PASS; commit.

### Task 2: Tuning resource
**Files:** `src/kart/kart_tuning.gd` (`class_name KartTuning extends Resource`), `data/kart_tuning.tres`, `tests/unit/test_kart_tuning.gd`.
Fields: `max_speed, reverse_speed, accel_curve: Curve (speed ratio→accel multiplier), accel, brake_decel, time_to_90,
turn_rate_curve: Curve (speed ratio→deg/s), extra_gravity, drag, grip, drift_grip, drift_min_speed, drift_turn_min,
drift_turn_max, drift_visual_angle, drift_tiers: PackedFloat32Array [0.8,1.6,2.4], boost_speed_bonus: PackedFloat32Array,
boost_duration: PackedFloat32Array, boost_impulse: PackedFloat32Array, air_control, align_speed, ball_radius,
seam_jitter_max, cam_*` (distance, height, fov_base, fov_kick, look_back).
- [ ] Test: resource loads, every field present and in spec ranges (tiers, extra_gravity 2–3, boost durations 0.5–1.5, time_to_90 ≤ 3).

### Task 3: Kart scene + controller (drive, steer, reverse)
**Files:** `src/kart/kart.tscn`, `src/kart/kart_controller.gd` (`class_name Kart extends Node3D`), `src/arena/greybox_arena.gd/.tscn`,
`tests/helpers/drive_harness.gd` (`class_name DriveHarness`), `tests/integration/test_kart_drive.gd`.
**Interfaces:** `Kart.tuning: KartTuning`; `Kart.set_input(f: InputFrame)`; `Kart.get_speed() -> float` (signed forward);
`Kart.get_heading() -> float` (yaw rad); `Kart.is_grounded() -> bool`; `Kart.apply_boost(tier: int)`;
`Kart.apply_knockback(impulse: Vector3, stun: float)` (M3 uses); signals `drift_tier_changed(tier)`, `boost_started(tier)`.
`DriveHarness.spawn(test: TestCase, arena_scene: PackedScene) -> Kart`; `DriveHarness.drive(kart, frame, ticks)`.
- [ ] Tests (M1-03/04/05 + Review Focus 1). Implement; PASS; commit.

### Task 4: Drift + boost + boost pads (M1-06/07/08)
**Files:** `src/kart/kart_controller.gd`, `src/arena/boost_pad.gd`, `tests/integration/test_kart_drift.gd`.

### Task 5: Seam test, visual alignment, bot drive (M1-09/10/11)
**Files:** `src/kart/kart_visual.gd`, `src/ai/bot_driver.gd` (`class_name BotDriver`, `func think(kart: Kart, tick: int) -> InputFrame`),
`tests/integration/test_seam.gd`, `test_kart_visual.gd`, `test_bot_drive.gd`. If the seam test fails under Jolt and
can't be fixed, switch to raycast suspension and log in DECISIONS.md.

### Task 6: Camera + touch controls (M1-12/14/15)
**Files:** `src/kart/kart_camera.gd`, `src/input/touch_controls.gd/.tscn`, `tests/integration/test_camera.gd`, `tests/unit/test_touch_controls.gd`.
`TouchControls.compute_layout(viewport: Vector2, safe: Rect2, dpi: float, ui_scale: float) -> Dictionary[String, Rect2]`.

### Task 7: Drive scene, screenshot script, APK (M1-16/17)
**Files:** `src/main/drive_test.tscn` (main scene for M1), `scripts/screenshot.sh`. Screenshot reviewed; APK sent; MANUAL_TESTS M1-17.

### Task 8: Close milestone (evidence, reviewer, progress, commit, push).
