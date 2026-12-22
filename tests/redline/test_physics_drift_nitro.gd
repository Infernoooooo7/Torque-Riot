extends TestCase
## REDLINE-PHYS: drifting and nitro, driven only by InputFrames.

const TICKS := 60

var world: Node3D
var car: RedlineCar

func _init() -> void:
	timeout_s = 90.0

func before_each() -> void:
	world = RedlineCourse.world(self)
	RedlineCourse.flat(world, 6000.0)

func _start(id: String, kmh: float, x: float = 0.0) -> RedlineCar:
	var c := RedlineCourse.car(world, id, Vector3(x, 0, 0))
	await physics_frames(10)
	RedlineCourse.rolling(c, kmh / 3.6)
	return c

func _travel(c: RedlineCar) -> float:
	var v := c.get_velocity()
	return atan2(-v.x, -v.z)

# ---------------------------------------------------------------- steering

func test_full_lock_never_spins_or_slides_away() -> void:
	for id: String in ["tanuki_s", "nocturne_x"]:
		car = await _start(id, 200.0)
		for i in 240:
			await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0 if i % 80 < 40 else -1.0), 1)
			assert_lt(absf(rad_to_deg(car.slip)), 12.0, "%s: planted while the stick is thrown side to side" % id)
		assert_false(car.is_drifting(), "no drift without asking")
		car.queue_free()

func test_steering_builds_up_smoothly() -> void:
	car = await _start("falcata_v10", 250.0)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0), 2)
	var early := absf(car.yaw_rate)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0), 40)
	var full := absf(car.yaw_rate)
	assert_lt(early, full * 0.35, "no twitch")
	await RedlineCourse.drive(self, car, InputFrame.make(1.0), 25)
	assert_lt(absf(car.yaw_rate), full * 0.1, "straight again soon after letting go")

func test_a_bend_needs_the_right_speed() -> void:
	# The same full-lock corner is wider the faster you go.
	var radii: Array[float] = []
	for kmh: float in [100.0, 200.0, 290.0]:
		car = await _start("falcata_v10", kmh)
		await RedlineCourse.drive(self, car, InputFrame.make(0.5, 1.0), 60)
		radii.append(car.get_speed() / absf(car.yaw_rate))
		var fits := car.corner_speed(radii[-1])
		assert_near(fits / car.get_speed(), 1.0, 0.06, "corner_speed() tells rivals the truth")
		car.queue_free()
	assert_gt(radii[1], radii[0] * 1.8)
	assert_gt(radii[2], radii[1] * 1.2)
	print("  falcata full-lock radius at 100/200/290 km/h: %.0f / %.0f / %.0f m" % radii)

# ---------------------------------------------------------------- drift

func test_drift_button_breaks_the_rear_loose_and_keeps_speed() -> void:
	for spec in RedlineCars.cars():
		car = await _start(str(spec.id), 180.0)
		var v0 := car.get_velocity().length()
		await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0, true), 30)
		assert_true(car.is_drifting(), "%s drifts" % spec.id)
		assert_eq(car.drift_dir, 1)
		await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0, true), 90)
		var deg := rad_to_deg(car.slip)
		assert_lt(deg, -25.0, "%s: nose into the corner, sliding left" % spec.id)
		assert_gt(deg, -60.0, "%s: no spin" % spec.id)
		assert_gt(car.get_velocity().length(), v0 * 0.85, "%s: speed mostly kept" % spec.id)
		print("  %s drift angle %.0f deg, %.0f -> %.0f km/h" % [spec.id, -deg, v0 * 3.6, car.get_velocity().length() * 3.6])
		car.queue_free()

func test_steer_controls_the_drift_angle() -> void:
	car = await _start("tanuki_s", 170.0)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, -1.0, true), 80)
	var wide := absf(car.slip)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, 0.0, true), 50)
	var mid := absf(car.slip)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, 0.4, true), 50)
	var small := absf(car.slip)
	assert_true(car.is_drifting(), "still sliding: the button is held")
	assert_gt(wide, mid * 1.2)
	assert_gt(mid, small * 1.1)

func test_a_tap_starts_it_and_letting_go_catches_it() -> void:
	car = await _start("roadhammer_440", 170.0)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0, true), 6)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0), 70)
	assert_true(car.is_drifting(), "one tap: the slide goes on while you steer into it")
	assert_gt(absf(car.slip), deg_to_rad(20.0))
	var before := _travel(car)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0), 60)
	assert_false(car.is_drifting(), "stick released: caught")
	assert_lt(absf(rad_to_deg(car.slip)), 3.0, "straight within a second")
	assert_lt(absf(rad_to_deg(angle_difference(before, _travel(car)))), 25.0, "no snap to where the nose pointed")
	assert_lt(absf(car.yaw_rate), 0.05, "and no fishtail")

func test_brake_and_steer_at_speed_drifts_too() -> void:
	car = await _start("halden_gt", 200.0)
	await RedlineCourse.drive(self, car, InputFrame.make(-1.0, -1.0), 20)
	assert_true(car.is_drifting())
	assert_eq(car.drift_dir, -1)

func test_flicking_the_stick_swings_into_the_other_drift() -> void:
	car = await _start("tanuki_s", 170.0)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0, true), 60)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, -1.0, true), 90)
	assert_eq(car.drift_dir, -1)
	assert_gt(car.slip, deg_to_rad(20.0), "sliding right")

func test_drifting_turns_tighter_than_gripping() -> void:
	var turned: Array[float] = []
	for drift: bool in [false, true]:
		car = await _start("falcata_v10", 200.0)
		await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0, drift), 30)
		var a := _travel(car)
		await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0, drift), 60)
		turned.append(absf(angle_difference(a, _travel(car))))
		car.queue_free()
	assert_gt(turned[1], turned[0] * 1.1)

func test_loose_cars_slide_further() -> void:
	var angle := {}
	for id: String in ["solenne_w16", "tanuki_s"]:
		car = await _start(id, 180.0)
		await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0, true), 100)
		angle[id] = absf(car.slip)
		car.queue_free()
	assert_gt(angle["tanuki_s"], float(angle["solenne_w16"]) + deg_to_rad(5.0))

# ---------------------------------------------------------------- nitro

func _full(c: RedlineCar) -> void:
	c.add_nitro(1.0, &"test")

func test_nitro_burns_for_its_capacity_and_goes_past_the_top() -> void:
	for id: String in ["brisk_rs", "solenne_w16"]:
		car = await _start(id, 0.0)
		RedlineCourse.rolling(car, car.stats.top_speed)
		_full(car)
		var events: Array[String] = []
		car.nitro_started.connect(func() -> void: events.append("on"))
		car.nitro_ended.connect(func() -> void: events.append("off"))
		var ticks := 0
		var best := 0.0
		car.set_input(InputFrame.make(1.0, 0.0, false, true))
		await physics_frames(1)
		while car.nitro_active and ticks < 600:
			ticks += 1
			best = maxf(best, car.get_speed())
			await physics_frames(1)
		assert_near(ticks / 60.0, car.stats.nitro_capacity, 0.1, "%s: a full tank lasts nitro_capacity" % id)
		assert_eq(events, ["on", "off"] as Array[String])
		assert_near(best / (car.stats.top_speed + car.stats.nitro_speed), 1.0, 0.03, "%s: top speed + nitro_speed" % id)
		print("  %s nitro %.2f s, %.0f km/h (%.0f)" % [id, ticks / 60.0, best * 3.6, (car.stats.top_speed + car.stats.nitro_speed) * 3.6])
		var last := car.get_speed()
		var worst := 0.0
		for i in 120:
			await RedlineCourse.drive(self, car, InputFrame.make(1.0), 1)
			worst = maxf(worst, last - car.get_speed())
			last = car.get_speed()
		assert_lt(worst * 60.0, 4.5, "%s: fades away smoothly" % id)
		car.queue_free()

func test_nitro_is_a_real_kick() -> void:
	var gain: Array[float] = []
	for fire: bool in [false, true]:
		car = await _start("kitsura_r", 150.0)
		_full(car)
		await RedlineCourse.drive(self, car, InputFrame.make(1.0, 0.0, false, fire), 60)
		gain.append(car.get_speed() - 150.0 / 3.6)
		car.queue_free()
	assert_gt(gain[1], gain[0] + 6.0, "at least 20 km/h more after a second")

func test_braking_and_empty_tank_stop_it() -> void:
	car = await _start("kitsura_r", 150.0)
	_full(car)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, 0.0, false, true), 10)
	assert_true(car.is_boosting(), "F_BOOSTING: other phones see it")
	await RedlineCourse.drive(self, car, InputFrame.make(-1.0, 0.0, false, true), 2)
	assert_false(car.nitro_active)

func test_surge_rule() -> void:
	# Let go and press again quickly with the tank above half: SURGE.
	var surges: Array[int] = [0]
	car = await _start("kitsura_r", 200.0)
	car.nitro_surged.connect(func() -> void: surges[0] += 1)
	_full(car)
	var on := InputFrame.make(1.0, 0.0, false, true)
	var off := InputFrame.make(1.0)
	await RedlineCourse.drive(self, car, on, 20)
	assert_eq(surges[0], 0, "not on the first press")
	await RedlineCourse.drive(self, car, off, 15)
	await RedlineCourse.drive(self, car, on, 20)
	assert_eq(surges[0], 1)
	assert_true(car.surging)
	await RedlineCourse.drive(self, car, off, 60)
	await RedlineCourse.drive(self, car, on, 10)
	assert_eq(surges[0], 1, "too late: a normal burn")
	while car.nitro > 0.45:
		await physics_frames(1)
	await RedlineCourse.drive(self, car, off, 10)
	await RedlineCourse.drive(self, car, on, 5)
	assert_eq(surges[0], 1, "tank below half: a normal burn")

func test_drifting_fills_the_tank() -> void:
	car = await _start("tanuki_s", 180.0)
	var got := {}
	car.nitro_gained.connect(func(r: StringName, a: float) -> void: got[r] = float(got.get(r, 0.0)) + a)
	var before := car.nitro
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0, true), 180)
	assert_gt(car.nitro, before + 0.25, "a 3 s drift is worth having")
	assert_lt(car.nitro, before + 0.7)
	assert_gt(float(got.get(RedlineCar.GAIN_DRIFT, 0.0)), 0.2, "and says why")
	print("  3 s drift: tank %.2f -> %.2f" % [before, car.nitro])

func test_draft_and_near_miss_fill_the_tank() -> void:
	var lead := await _start("brisk_rs", 200.0)
	lead.set_input(InputFrame.make(1.0))
	car = RedlineCourse.car(world, "kitsura_r", lead.get_kart_position() + Vector3(0.5, 0, 25))
	RedlineCourse.rolling(car, 200.0 / 3.6)
	var why: Array[StringName] = []
	var passed: Array[RedlineCar] = []
	car.nitro_gained.connect(func(r: StringName, _a: float) -> void: why.append(r))
	car.near_miss.connect(func(o: RedlineCar) -> void: passed.append(o))
	await RedlineCourse.drive(self, car, InputFrame.make(0.8), 60)
	assert_true(car.drafting, "in the tow")
	assert_true(car.draft_car == lead)
	assert_true(why.has(RedlineCar.GAIN_DRAFT))
	# Now pull out and squeeze past on nitro.
	_full(car)
	for i in 300:
		var x := car.get_kart_position().x - lead.get_kart_position().x
		var steer := clampf((2.6 - x) * 0.2 - car.get_velocity().x * 0.2, -0.5, 0.5)
		await RedlineCourse.drive(self, car, InputFrame.make(1.0, steer, false, true), 1)
	assert_true(passed.size() == 1 and passed[0] == lead, "one near miss for one pass (%d)" % passed.size())
	assert_true(why.has(RedlineCar.GAIN_NEAR))
	assert_gt((lead.get_kart_position() - car.get_kart_position()).z, 5.0, "past")
