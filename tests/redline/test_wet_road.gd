extends TestCase
## 2.2: a wet road drives like one. The car slides before it turns, the power pushes the tail out, a
## drift hangs wider and takes longer to catch, brakes and launches are longer; and it never spins.

const WET_GRIP := 0.75  ## what a storm gives (ModeDef.rain_grip_mult)

var world: Node3D

func _init() -> void:
	timeout_s = 90.0

func before_each() -> void:
	world = RedlineCourse.world(self)
	RedlineCourse.flat(world, 6000.0)

func _start(id: String, kmh: float, wet: bool) -> RedlineCar:
	var c := RedlineCourse.car(world, id)
	c.wet = 1.0 if wet else 0.0
	c.grip_mult = WET_GRIP if wet else 1.0
	await physics_frames(10)
	if kmh > 0.0:
		RedlineCourse.rolling(c, kmh / 3.6)
	return c

func test_power_in_a_wet_bend_steps_the_tail_out() -> void:
	for id: String in ["tanuki_s", "falcata_v10", "solenne_w16"]:
		var out: Array[float] = []
		for wet: bool in [false, true]:
			var c := await _start(id, 170.0, wet)
			var most := 0.0
			for i in 90:
				await RedlineCourse.drive(self, c, InputFrame.make(1.0, 1.0), 1)
				most = maxf(most, absf(rad_to_deg(c.slip)))
			assert_false(c.is_drifting(), "%s: no drift asked for" % id)
			out.append(most)
			if wet:  # lifting and straightening brings it back by itself
				await RedlineCourse.drive(self, c, InputFrame.make(0.0), 60)
				assert_lt(absf(rad_to_deg(c.slip)), 2.5, "%s: it comes back" % id)
			c.queue_free()
		assert_gt(out[1], out[0] + 4.0, "%s: the tail moves in the wet" % id)
		assert_lt(out[1], 24.0, "%s: but it never spins" % id)
		print("  %s most slide: dry %.1f, wet %.1f deg" % [id, out[0], out[1]])

func test_a_wet_drift_hangs_wider_and_is_slower_to_catch() -> void:
	var angle: Array[float] = []
	var ticks: Array[int] = []
	for wet: bool in [false, true]:
		var c := await _start("falcata_v10", 180.0, wet)
		await RedlineCourse.drive(self, c, InputFrame.make(1.0, 1.0, true), 110)
		assert_true(c.is_drifting())
		angle.append(absf(rad_to_deg(c.slip)))
		var n := 0
		while absf(rad_to_deg(c.slip)) > 5.0 and n < 240:
			await RedlineCourse.drive(self, c, InputFrame.make(1.0), 1)
			n += 1
		ticks.append(n)
		c.queue_free()
	assert_gt(angle[1], angle[0] + 3.0, "wider")
	assert_lt(angle[1], 65.0, "no spin")
	assert_gt(ticks[1], int(ticks[0] * 1.25), "longer to catch")
	assert_lt(ticks[1], 120, "caught within two seconds")
	print("  drift dry/wet: %.0f/%.0f deg, caught in %d/%d ticks" % [angle[0], angle[1], ticks[0], ticks[1]])

func test_brakes_and_launches_are_longer() -> void:
	var stop: Array[float] = []
	var launch: Array[int] = []
	for wet: bool in [false, true]:
		var c := await _start("falcata_v10", 200.0, wet)
		var from := c.get_kart_position()
		var n := 0
		while c.get_speed() > 1.0 and n < 900:
			await RedlineCourse.drive(self, c, InputFrame.make(-1.0), 1)
			n += 1
		stop.append(from.distance_to(c.get_kart_position()))
		c.queue_free()
		c = await _start("falcata_v10", 0.0, wet)
		n = 0
		while c.get_speed() < 100.0 / 3.6 and n < 900:
			await RedlineCourse.drive(self, c, InputFrame.make(1.0), 1)
			n += 1
		launch.append(n)
		c.queue_free()
	assert_gt(stop[1], stop[0] * 1.2, "200-0 takes more road")
	assert_gt(launch[1], int(launch[0] * 1.2), "0-100 takes longer")
	assert_lt(launch[1], int(launch[0] * 1.8), "but it still goes")
	print("  200-0 %.0f/%.0f m, 0-100 %.2f/%.2f s" % [stop[0], stop[1], launch[0] / 60.0, launch[1] / 60.0])

func test_a_storm_race_wets_the_cars_on_the_host_and_the_client_side() -> void:
	var s := CombatHarness.session(self, {"mode": "redline", "track": "neon_bay", "race_laps": 1, "weather": "storm"})
	await physics_frames(4)
	for id: int in s.karts:
		assert_gt((s.karts[id] as Kart).wet, 0.5, "standing water under every car")
	s.queue_free()
