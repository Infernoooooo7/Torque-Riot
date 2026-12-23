class_name KartTuning
extends Resource
## Every kart handling value (SPEC §3). Values live in res://data/kart_tuning.tres only.

@export_group("Speed")
@export var max_speed: float  ## m/s, top speed without boost
@export var reverse_speed: float  ## m/s
@export var accel: float  ## m/s² at standstill
@export var accel_curve: Curve  ## x = speed / current max (0..1), y = accel multiplier
@export var time_to_90: float  ## s, design target to reach 90% of max_speed (tests assert it)
@export var brake_decel: float  ## m/s² when braking while rolling forward
@export var coast_drag: float  ## 1/s velocity decay with no throttle
@export var overspeed_decel: float  ## m/s² back down to the current cap after a boost ends
@export var tar_drag_factor: float  ## overspeed_decel multiplier while a slow zone caps speed
@export var hold_speed: float  ## m/s below which an idle kart is held on slopes

@export_group("Steering & grip")
@export var turn_rate_curve: Curve  ## x = |speed| / max_speed, y = turn rate in deg/s at full steer
@export var grip: float  ## 1/s, how fast lateral velocity is removed
@export var air_control: float  ## 0..1 multiplier on steering and accel while airborne
@export var steer_deadzone: float  ## |steer| needed to start a drift
@export var reverse_accel_factor: float  ## reverse accel as a fraction of accel

@export_group("Drift")
@export var drift_min_speed: float  ## m/s
@export var drift_grip: float  ## 1/s lateral grip while drifting
@export var wet_grip: float  ## share of grip left on standing water (times Kart.wet)
@export var wet_drift_grip: float  ## share of drift_grip left: the weight keeps sliding
@export var drift_turn_min: float  ## deg/s with steer held against the drift
@export var drift_turn_max: float  ## deg/s with steer held into the drift
@export var drift_visual_angle: float  ## deg yaw offset of the visual kart (15–30)
@export var drift_tiers: PackedFloat32Array  ## s of charge for tier 1, 2, 3
@export var drift_full_turn_speed_ratio: float  ## speed/max_speed at which drift turn rate is full
@export var drift_cancel_speed: float  ## m/s: a drift below this ends without boost
@export var drift_max_slip: float  ## deg: max angle between heading and travel while drifting (test bound)

@export_group("Boost")
@export var boost_speed_bonus: PackedFloat32Array  ## m/s added to max_speed per tier
@export var boost_duration: PackedFloat32Array  ## s per tier (0.5–1.5)
@export var boost_impulse: PackedFloat32Array  ## m/s instant forward velocity per tier
@export var hard_speed_cap: float  ## m/s absolute clamp on ball velocity
@export var knockback_air_time: float  ## s after a knockback during which ground-stick is off

@export_group("Body")
@export var ball_radius: float  ## m
@export var ball_mass: float  ## kg
@export var extra_gravity: float  ## multiplier on gravity (2–3)
@export var ground_probe: float  ## m beyond ball radius that still counts as grounded
@export var align_speed: float  ## 1/s, visual slerp rate to ground normal
@export var stun_spin_rate: float  ## deg/s visual spin while stunned
@export var seam_jitter_max: float  ## m, allowed vertical jitter crossing floor seams

@export_group("Camera")
@export var cam_distance: float
@export var cam_height: float
@export var cam_look_height: float
@export var cam_fov_base: float
@export var cam_fov_kick: float  ## extra degrees at max speed
@export var cam_yaw_rate: float = 5.0  ## 1/s, how fast the camera swings round behind the kart
@export var cam_look_ahead_s: float = 0.12  ## s of velocity the camera looks ahead
@export var cam_look_ahead_max: float = 3.0  ## m
@export var cam_velocity_follow: float = 0.6  ## 0 = follow the nose, 1 = follow the travel direction
@export var cam_velocity_follow_speed: float = 4.0  ## m/s before travel direction counts
@export var cam_follow_rate: float  ## 1/s
@export var cam_far_distance: float = 9.5  ## 1.0.15 far chase view: arm length (m)
@export var cam_far_height: float = 4.4  ## m above the kart
@export var cam_hood_up: float = 0.32  ## hood view: m above the bonnet point
@export var cam_hood_back: float = 0.55  ## hood view: m back from the bonnet point (the bonnet shows below)
@export var cam_hood_fov: float = 80.0  ## hood view: wider, to keep the speed sense up close
@export var cam_hood_pitch: float = 4.0  ## hood view: degrees looking down at the road

## Current speed cap for a given boost tier (0 = no boost).
func speed_cap(boost_tier: int) -> float:
	if boost_tier <= 0 or boost_tier > boost_speed_bonus.size():
		return max_speed
	return max_speed + boost_speed_bonus[boost_tier - 1]
