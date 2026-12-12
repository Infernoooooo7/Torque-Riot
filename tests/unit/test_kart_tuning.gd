extends TestCase
## M1-01: tuning resource holds every handling value within SPEC ranges.

const FIELDS: PackedStringArray = ["max_speed", "reverse_speed", "accel", "accel_curve", "time_to_90",
	"turn_rate_curve", "grip", "air_control", "drift_min_speed", "drift_grip", "drift_visual_angle",
	"drift_tiers", "boost_speed_bonus", "boost_duration", "boost_impulse", "extra_gravity", "align_speed",
	"coast_drag", "ball_radius", "cam_fov_base", "cam_fov_kick"]

func test_resource_loads_with_all_fields() -> void:
	var t: KartTuning = load("res://data/kart_tuning.tres")
	assert_true(t != null)
	for f in FIELDS:
		var v: Variant = t.get(f)
		assert_true(v != null, f)
		if v is float:
			assert_gt(v, 0.0, f)

func test_spec_ranges() -> void:
	var t: KartTuning = load("res://data/kart_tuning.tres")
	assert_eq(t.drift_tiers, PackedFloat32Array([0.8, 1.6, 2.4]))
	assert_true(t.extra_gravity >= 2.0 and t.extra_gravity <= 3.0, "extra gravity 2-3x")
	assert_true(t.drift_visual_angle >= 15.0 and t.drift_visual_angle <= 30.0, "drift yaw 15-30")
	assert_true(t.time_to_90 <= 3.0, "time_to_90 <= 3 s")
	assert_eq(t.boost_duration.size(), 3)
	for d in t.boost_duration:
		assert_true(d >= 0.5 and d <= 1.5, "boost duration 0.5-1.5")
	assert_true(t.hard_speed_cap > t.speed_cap(3), "hard cap above tier-3 boost")
	assert_eq(t.speed_cap(0), t.max_speed)
