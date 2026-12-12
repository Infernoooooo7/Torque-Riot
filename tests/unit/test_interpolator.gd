extends TestCase
## M2-07: Hermite interpolation, configurable delay, bounded extrapolation.

func _feed(i: SnapshotInterpolator, v: Vector3, until_ms: float) -> void:
	var t := 0.0
	while t <= until_ms:
		i.push(t, v * (t / 1000.0), v, Quaternion.IDENTITY, 0)
		t += 1000.0 / 30.0

func test_constant_velocity_is_exact() -> void:
	var i := SnapshotInterpolator.new()
	var v := Vector3(10, 0, -5)
	_feed(i, v, 1000.0)
	for now: float in [400.0, 523.0, 777.7]:
		var s := i.sample_at(now)
		var expect := v * ((now - i.delay_ms) / 1000.0)
		assert_true((s["position"] as Vector3).is_equal_approx(expect), "at %f: %s vs %s" % [now, s["position"], expect])

func test_hermite_uses_velocity_tangents() -> void:
	var i := SnapshotInterpolator.new()
	# Curved motion: position along a circle, velocity tangent. Midpoint should bulge outwards like the arc.
	var r := 10.0
	var w := 1.0  # rad/s
	for k in 4:
		var t := k * 100.0
		var a := w * t / 1000.0
		i.push(t, Vector3(r * cos(a), 0, r * sin(a)), Vector3(-r * w * sin(a), 0, r * w * cos(a)), Quaternion.IDENTITY, 0)
	var s := i.sample_at(150.0 + i.delay_ms)
	var a_mid := w * 0.15
	var truth := Vector3(r * cos(a_mid), 0, r * sin(a_mid))
	var linear := Vector3(r * cos(0.1), 0, r * sin(0.1)).lerp(Vector3(r * cos(0.2), 0, r * sin(0.2)), 0.5)
	var err_h := (s["position"] as Vector3).distance_to(truth)
	assert_lt(err_h, truth.distance_to(linear) * 0.2, "hermite much closer to the arc than linear")

func test_delay_configurable_and_clamped() -> void:
	var i := SnapshotInterpolator.new()
	assert_eq(i.delay_ms, 100.0)
	i.delay_ms = 20.0
	assert_eq(i.delay_ms, 50.0)
	i.delay_ms = 500.0
	assert_eq(i.delay_ms, 150.0)
	i.delay_ms = 75.0
	assert_eq(i.delay_ms, 75.0)

func test_extrapolation_capped_at_100ms() -> void:
	var i := SnapshotInterpolator.new()
	var v := Vector3(20, 0, 0)
	_feed(i, v, 500.0)
	var newest := i.samples[-1]
	var far := i.sample_at(newest.time_ms + i.delay_ms + 2000.0)
	var expect := newest.position + v * (NetConstants.MAX_EXTRAPOLATION_MS / 1000.0)
	assert_true((far["position"] as Vector3).is_equal_approx(expect), "held at +100 ms: %s" % far["position"])

func test_rotation_slerps() -> void:
	var i := SnapshotInterpolator.new()
	i.push(0.0, Vector3.ZERO, Vector3.ZERO, Quaternion(Vector3.UP, 0.0), 0)
	i.push(100.0, Vector3.ZERO, Vector3.ZERO, Quaternion(Vector3.UP, 1.0), 0)
	var s := i.sample_at(50.0 + i.delay_ms)
	assert_near((s["rotation"] as Quaternion).get_euler().y, 0.5, 0.001)

func test_out_of_order_samples_ignored() -> void:
	var i := SnapshotInterpolator.new()
	assert_true(i.push(100.0, Vector3.ZERO, Vector3.ZERO, Quaternion.IDENTITY, 0))
	assert_false(i.push(50.0, Vector3.ONE, Vector3.ZERO, Quaternion.IDENTITY, 0))
	assert_eq(i.samples.size(), 1)
