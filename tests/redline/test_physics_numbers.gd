extends TestCase
## REDLINE-PHYS: every car does what its stats say, measured by driving it with InputFrames.

const KMH := 3.6
const TOL := 0.05
const LANE := 60.0

func _init() -> void:
	timeout_s = 120.0

func _field(levels: Dictionary = {}) -> Array[RedlineCar]:
	var w := RedlineCourse.world(self)
	RedlineCourse.flat(w, 12000.0)
	var out: Array[RedlineCar] = []
	for spec in RedlineCars.cars():
		out.append(RedlineCourse.car(w, str(spec.id), Vector3((out.size() - (RedlineCars.cars().size() - 1) * 0.5) * LANE, 0, 5500), 0.0, levels))
	await physics_frames(20)
	return out

func _check(name: String, got: float, want: float) -> void:
	assert_near(got / want, 1.0, TOL, "%s: %.2f vs stats %.2f" % [name, got, want])

func _acceleration_and_top(levels: Dictionary) -> void:
	var cars := await _field(levels)
	var t100 := {}
	var t95 := {}
	for tick in 60 * 40:
		for c in cars:
			c.set_input(InputFrame.make(1.0))
			if c.get_speed() * KMH >= 100.0 and not t100.has(c):
				t100[c] = tick / 60.0
			if c.get_speed() >= c.stats.top_speed * 0.95 and not t95.has(c):
				t95[c] = tick / 60.0
		await physics_frames(1)
	for c in cars:
		_check("%s 0-100 s" % c.spec.id, float(t100.get(c, 99.0)), c.stats.accel_0_100)
		_check("%s top km/h" % c.spec.id, c.get_speed() * KMH, c.stats.top_speed * KMH)
		assert_lt(float(t95.get(c, 99.0)), 22.0, "%s: near its top within a long straight" % c.spec.id)
		print("  %s 0-100 %.2f s (%.2f), top %.0f km/h (%.0f), 95%% in %.1f s, gear %d" % [c.spec.id, t100.get(c, 99.0),
			c.stats.accel_0_100, c.get_speed() * KMH, c.stats.top_speed * KMH, t95.get(c, 99.0), c.gear])

func test_acceleration_and_top_speed_match_the_stats() -> void:
	await _acceleration_and_top({})

func test_upgrades_are_felt_on_the_road() -> void:
	await _acceleration_and_top(RedlineUpgrades.maxed())

func test_braking_matches_the_stats() -> void:
	var cars := await _field()
	var from := {}
	var dist := {}
	for c in cars:
		RedlineCourse.rolling(c, 32.0)
	for tick in 60 * 5:
		for c in cars:
			c.set_input(InputFrame.make(-1.0 if not dist.has(c) else 0.0))
			if c.get_speed() * KMH <= 100.0 and not from.has(c):
				from[c] = [c.get_kart_position(), c.get_speed()]
			if c.get_speed() < 0.3 and from.has(c) and not dist.has(c):
				dist[c] = c.get_kart_position().distance_to(from[c][0])
		await physics_frames(1)
	for c in cars:
		var v: float = from[c][1]
		var want := v * v / (2.0 * c.stats.brake_g * 9.81)
		_check("%s 100-0 m" % c.spec.id, float(dist.get(c, 999.0)), want)
		print("  %s 100-0 %.1f m (%.1f)" % [c.spec.id, dist.get(c, 999.0), want])

func test_cornering_g_matches_the_stats() -> void:
	var cars := await _field()
	for c in cars:
		RedlineCourse.rolling(c, 27.0)
	var turned := {}
	for tick in 60 * 4:
		for c in cars:  # hold about 100 km/h at full lock
			c.set_input(InputFrame.make(1.0 if c.get_speed() * KMH < 99.0 else 0.0, 1.0))
			if tick >= 90:
				var before: Vector3 = c.get_meta("v", c.get_velocity())
				turned[c] = float(turned.get(c, 0.0)) + before.signed_angle_to(c.get_velocity(), Vector3.DOWN) * c.get_speed() * 60.0
			c.set_meta("v", c.get_velocity())
		await physics_frames(1)
	for c in cars:
		var g := float(turned[c]) / 150.0 / 9.81
		_check("%s lateral g" % c.spec.id, g, c.stats.grip)
		assert_false(c.is_drifting(), "gripping")
		print("  %s cornering %.2f g (%.2f)" % [c.spec.id, g, c.stats.grip])
