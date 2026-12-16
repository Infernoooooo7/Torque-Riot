extends TestCase
## TILT-STEERING: pure roll -> steer rules (dead zone, full lock, clamping, both landscape
## orientations, sensitivity, calibration offset) and frame-rate independent smoothing.

const G := 9.81
var t: TiltTuning = load("res://data/tilt_tuning.tres")

## Reaction-to-gravity reading in screen coordinates (x right, y up, z out of the screen) for a phone
## held in landscape, reclined `pitch_deg` and rolled `roll_deg` (right edge down = positive).
## `turned` = the sensor frame is the 180°-rotated landscape.
static func reading(roll_deg: float, pitch_deg: float = 40.0, turned: bool = false) -> Vector3:
	var r := deg_to_rad(roll_deg)
	var p := deg_to_rad(pitch_deg)
	var g := Vector3(-G * sin(r), G * cos(r) * cos(p), G * cos(r) * sin(p))
	return Vector3(-g.x, -g.y, g.z) if turned else g

func after_each() -> void:
	TiltSteer.gravity_override = Callable()

func test_roll_from_reading() -> void:
	assert_near(TiltSteer.roll_deg(reading(0.0), t), 0.0, 0.01, "level")
	assert_near(TiltSteer.roll_deg(reading(15.0), t), 15.0, 0.01, "right edge down = positive")
	assert_near(TiltSteer.roll_deg(reading(-15.0), t), -15.0, 0.01, "left edge down = negative")
	assert_near(TiltSteer.roll_deg(reading(15.0, 10.0), t), 15.0, 0.01, "pitch does not change roll")
	assert_near(TiltSteer.roll_deg(reading(15.0, 80.0), t), 15.0, 0.01, "nearly flat still reads")

func test_dead_zone() -> void:
	assert_eq(TiltSteer.steer_from_roll(0.0, 0.0, 1.0, t), 0.0)
	assert_eq(TiltSteer.steer_from_roll(t.dead_zone_deg * 0.9, 0.0, 1.0, t), 0.0, "inside the dead zone")
	assert_eq(TiltSteer.steer_from_roll(-t.dead_zone_deg * 0.9, 0.0, 1.0, t), 0.0)
	var just_out := TiltSteer.steer_from_roll(t.dead_zone_deg + 0.5, 0.0, 1.0, t)
	assert_gt(just_out, 0.0, "starts just outside")
	assert_lt(just_out, 0.1, "and starts small (no jump)")

func test_full_lock_and_clamp() -> void:
	assert_near(TiltSteer.steer_from_roll(t.full_lock_deg, 0.0, 1.0, t), 1.0, 0.0001, "full lock")
	assert_near(TiltSteer.steer_from_roll(-t.full_lock_deg, 0.0, 1.0, t), -1.0, 0.0001)
	assert_eq(TiltSteer.steer_from_roll(80.0, 0.0, 1.0, t), 1.0, "clamped")
	assert_eq(TiltSteer.steer_from_roll(-170.0, 0.0, 1.0, t), -1.0, "clamped")
	var half := TiltSteer.steer_from_roll((t.full_lock_deg + t.dead_zone_deg) * 0.5, 0.0, 1.0, t)
	assert_near(half, 0.5, 0.0001, "linear between dead zone and full lock")

func test_sensitivity() -> void:
	var a := 10.0
	var normal := TiltSteer.steer_from_roll(a, 0.0, 1.0, t)
	assert_gt(TiltSteer.steer_from_roll(a, 0.0, 2.0, t), normal, "higher = more steer for the same tilt")
	assert_lt(TiltSteer.steer_from_roll(a, 0.0, 0.5, t), normal, "lower = less")
	assert_near(TiltSteer.steer_from_roll(t.full_lock_deg / 2.0, 0.0, 2.0, t), 1.0, 0.0001,
		"sensitivity 2 reaches full lock at half the angle")
	assert_eq(TiltSteer.steer_from_roll(t.dead_zone_deg * 0.9, 0.0, 2.0, t), 0.0,
		"the dead zone stays in real degrees")

func test_calibration_offset() -> void:
	var neutral := 12.0
	assert_eq(TiltSteer.steer_from_roll(12.0, neutral, 1.0, t), 0.0, "held at neutral = straight")
	assert_gt(TiltSteer.steer_from_roll(22.0, neutral, 1.0, t), 0.0, "past neutral to the right")
	assert_lt(TiltSteer.steer_from_roll(2.0, neutral, 1.0, t), 0.0, "back from neutral = left")
	assert_near(TiltSteer.steer_from_roll(neutral + t.full_lock_deg, neutral, 1.0, t), 1.0, 0.0001)

func test_both_landscape_orientations() -> void:
	# Same physical tilt; the sensor frame is either the screen's or turned 180° (Android does not
	# always report a 180° landscape flip).
	for turned: bool in [false, true]:
		var flipped := TiltSteer.is_turned(reading(0.0, 40.0, turned), false, t)
		assert_eq(flipped, turned, "turned frame detected = %s" % turned)
		var right := TiltSteer.screen_roll_deg(reading(15.0, 40.0, turned), flipped, t)
		var left := TiltSteer.screen_roll_deg(reading(-15.0, 40.0, turned), flipped, t)
		assert_near(right, 15.0, 0.01, "right edge down steers right (turned=%s)" % turned)
		assert_near(left, -15.0, 0.01, "left edge down steers left (turned=%s)" % turned)
		assert_gt(TiltSteer.steer_from_roll(right, 0.0, 1.0, t), 0.0)
		assert_lt(TiltSteer.steer_from_roll(left, 0.0, 1.0, t), 0.0)

func test_turn_detection_has_hysteresis() -> void:
	var flat := Vector3(0.0, 0.0, G)  # screen-up axis level: keep the last answer
	assert_true(TiltSteer.is_turned(flat, true, t))
	assert_false(TiltSteer.is_turned(flat, false, t))
	assert_false(TiltSteer.is_turned(reading(0.0, 40.0), true, t), "upright again")

func test_smoothing_is_frame_rate_independent() -> void:
	# One 1/30 s step equals two 1/60 s steps.
	var one := TiltSteer.smooth(0.0, 1.0, 1.0 / 30.0, t.smoothing_s)
	var two := TiltSteer.smooth(TiltSteer.smooth(0.0, 1.0, 1.0 / 60.0, t.smoothing_s), 1.0, 1.0 / 60.0, t.smoothing_s)
	assert_near(one, two, 0.0001)
	assert_gt(one, 0.0, "moves towards the target")
	assert_lt(one, 1.0, "but not all at once")
	assert_eq(TiltSteer.smooth(0.2, 1.0, 1.0 / 60.0, 0.0), 1.0, "0 = no smoothing")

func test_instance_reads_the_injected_source_and_calibrates() -> void:
	var g := reading(10.0)
	TiltSteer.gravity_override = func() -> Vector3: return g
	var ts := TiltSteer.new()
	assert_near(ts.current_roll_deg(), 10.0, 0.01)
	var v := 0.0
	for i in 60:
		v = ts.sample(1.0 / 60.0)
	assert_gt(v, 0.2, "tilted right steers right")
	ts.neutral_deg = ts.current_roll_deg()  # calibrate here
	for i in 60:
		v = ts.sample(1.0 / 60.0)
	assert_near(v, 0.0, 0.001, "calibrated: this tilt is straight")
	g = Vector3.ZERO  # no sensor
	for i in 60:
		v = ts.sample(1.0 / 60.0)
	assert_near(v, 0.0, 0.001, "no reading = straight")
