extends TestCase
## REDLINE-PHYS: hills, banks, crests, ramps, landings, walls and other cars, driven by InputFrames.

var world: Node3D

func _init() -> void:
	timeout_s = 90.0

func before_each() -> void:
	world = RedlineCourse.world(self)

func _gas(steer: float = 0.0, fire: bool = false) -> InputFrame:
	return InputFrame.make(1.0, steer, false, fire)

func _fast(id: String, pos: Vector3, speed: float, heading: float = 0.0) -> RedlineCar:
	var c := RedlineCourse.car(world, id, pos, heading)
	await physics_frames(10)
	RedlineCourse.rolling(c, speed)
	return c

# ---------------------------------------------------------------- the road

func test_rolling_hills_at_top_speed_stay_smooth() -> void:
	# 12 m high hills 400 m apart: vertical radius ~340 m, felt but driveable at 300 km/h.
	var height := func(s: float) -> float: return 6.0 * (1.0 - cos(s * TAU / 400.0)) if s > 0.0 else 0.0
	RedlineCourse.road(world, 2400.0, 40.0, height)
	var c := await _fast("falcata_v10", Vector3.ZERO, 55.0)
	var worst := 0.0
	var air := 0
	var walls: Array[float] = []
	c.wall_hit.connect(func(s: float) -> void: walls.append(s))
	var slowest := INF
	for i in 1300:
		await RedlineCourse.drive(self, c, _gas(), 1)
		var p := c.get_kart_position()
		if p.z < -2300.0:
			break
		if c.grounded:
			worst = maxf(worst, absf(p.y - float(height.call(-p.z))))
		else:
			air += 1
		slowest = minf(slowest, c.get_speed())
	assert_lt(worst, 0.12, "the car sits on the road (off by %.3f m)" % worst)
	assert_eq(walls.size(), 0, "a hill is not a wall")
	assert_gt(slowest, 50.0, "no speed lost to the shape of the road")
	assert_lt(absf(c.get_kart_position().x), 0.5, "straight")
	print("  hills: worst %.3f m off the road, %d ticks in the air, %.0f km/h at the end" % [worst, air, c.get_speed() * 3.6])

func test_climbing_costs_speed_and_descending_gives_it() -> void:
	var v := {}
	for grade: float in [-0.1, 0.0, 0.1]:
		RedlineCourse.road(world, 900.0, 20.0, func(s: float) -> float: return maxf(0.0, s) * grade, Callable(), grade * 1000.0)
		var c := await _fast("halden_gt", Vector3(grade * 1000.0, 0, 0), 40.0)
		await RedlineCourse.drive(self, c, _gas(), 240)
		v[grade] = c.get_speed()
	assert_gt(v[-0.1], float(v[0.0]) + 1.0)
	assert_lt(v[0.1], float(v[0.0]) - 1.0)

func test_banked_road_holds_the_car() -> void:
	RedlineCourse.road(world, 1600.0, 30.0, Callable(), func(s: float) -> float: return clampf(s / 10.0, 0.0, 20.0))
	var c := await _fast("falcata_v10", Vector3.ZERO, 80.0)
	await RedlineCourse.drive(self, c, _gas(), 600)
	assert_true(c.grounded)
	assert_near(rad_to_deg(c.body_basis().y.angle_to(Vector3.UP)), 20.0, 1.0, "leaning with the road")
	assert_lt(absf(c.get_kart_position().x), 1.0, "doesn't slide down the bank")
	# And the bank adds grip in the corner it was built for.
	await RedlineCourse.drive(self, c, _gas(0.6), 1)
	var flat_limit := c.max_lateral(c.get_speed())
	var yaw_most := 0.0
	for i in 40:
		await RedlineCourse.drive(self, c, _gas(1.0), 1)
		yaw_most = maxf(yaw_most, absf(c.yaw_rate) * c.get_speed())
	assert_gt(yaw_most, flat_limit * 1.05)

func test_parked_on_a_slope_stays_parked() -> void:
	RedlineCourse.road(world, 200.0, 20.0, func(s: float) -> float: return s * 0.12, Callable(), 0.0, 100.0)
	var c := RedlineCourse.car(world, "brisk_rs", Vector3(0, 0.05, 0))
	await RedlineCourse.drive(self, c, InputFrame.new(), 60)
	var p := c.get_kart_position()
	await RedlineCourse.drive(self, c, InputFrame.new(), 180)
	assert_lt(p.distance_to(c.get_kart_position()), 0.05)

func test_a_ramp_jumps_and_lands() -> void:
	# A 10 deg kicker, 24 m long, then flat road: straight onto it at top speed.
	var height := func(s: float) -> float: return clampf(s - 200.0, 0.0, 24.0) * 0.176 if s < 224.5 else 0.0
	RedlineCourse.road(world, 1600.0, 20.0, height)
	var c := await _fast("nocturne_x", Vector3.ZERO, 90.0)
	var landings: Array[float] = []
	c.landed.connect(func(s: float) -> void: landings.append(s))
	var walls: Array[int] = [0]
	c.wall_hit.connect(func(_s: float) -> void: walls[0] += 1)
	var top := 0.0
	var longest := 0.0
	var worst_tilt := 0.0
	for i in 500:
		await RedlineCourse.drive(self, c, _gas(), 1)
		top = maxf(top, c.get_kart_position().y)
		longest = maxf(longest, c.air_time)
		worst_tilt = maxf(worst_tilt, rad_to_deg(c.body_basis().y.angle_to(Vector3.UP)))
		if landings.size() > 0 and c.air_time == 0.0 and i > 300:
			break
	assert_eq(walls[0], 0, "the ramp is road, not a wall")
	assert_gt(longest, 1.0, "real air")
	assert_lt(longest, 4.0, "but back down soon")
	assert_eq(landings.size(), 1, "one clean landing")
	assert_gt(landings[0] if landings.size() > 0 else 0.0, 4.0)
	assert_lt(worst_tilt, 16.0, "level flight")
	assert_gt(c.get_speed(), 85.0, "speed kept")
	assert_near(c.get_kart_position().y, 0.0, 0.05, "on the road again")
	print("  ramp at 324 km/h: %.1f m high, %.2f s in the air, lands at %.1f m/s, %.0f km/h after" % [top, longest, landings[0] if landings.size() > 0 else 0.0, c.get_speed() * 3.6])

func test_fast_crest_flies_slow_crest_does_not() -> void:
	var air: Array[float] = []
	for speed: float in [30.0, 95.0]:
		var x := speed * 10.0
		RedlineCourse.road(world, 1200.0, 20.0, func(s: float) -> float: return 8.0 * (1.0 - cos(clampf(s - 100.0, 0.0, 200.0) * TAU / 200.0)) * 0.5, Callable(), x)
		var c := await _fast("solenne_w16", Vector3(x, 0, 0), speed)
		var most := 0.0
		for i in 400:
			var hold := InputFrame.make(1.0 if c.get_speed() < speed else 0.0)
			await RedlineCourse.drive(self, c, hold, 1)
			most = maxf(most, c.air_time)
			if c.get_kart_position().z < -500.0:
				break
		air.append(most)
	assert_eq(air[0], 0.0, "planted at 108 km/h")
	assert_gt(air[1], 0.4, "flying at 340")

# ---------------------------------------------------------------- walls

func test_nothing_goes_through_a_wall() -> void:
	RedlineCourse.flat(world)
	var i := 0
	for deg: float in [2.0, 5.0, 10.0, 20.0, 35.0, 50.0, 70.0, 90.0]:
		var x0 := (i - 4) * 300.0
		i += 1
		RedlineCourse.wall(world, Vector3(x0, 0, 800), Vector3(x0, 0, -1500))
		var into := deg_to_rad(deg)
		var start := Vector3(x0 - 3.0 - 45.0 * sin(into), 0, 0)
		var c := await _fast("solenne_w16", start, 118.0, -into)  # nose turned right, into the wall
		c.add_nitro(1.0, &"test")
		var hits: Array[float] = []
		c.wall_hit.connect(func(s: float) -> void: hits.append(s))
		var past := -INF
		var nose := -INF
		var after := -1.0
		for t in 90:
			await RedlineCourse.drive(self, c, _gas(0.0, true), 1)
			past = maxf(past, c.get_kart_position().x)
			nose = maxf(nose, (c.get_kart_position() + c.forward_dir() * 2.25).x)
			if hits.size() > 0 and after < 0.0:
				after = 0.0
			elif after == 0.0:
				after = c.get_speed()
		assert_gt(hits.size(), 0, "%.0f deg: hit it" % deg)
		assert_lt(past, x0 - 0.7, "%.0f deg: stays on its side" % deg)
		assert_lt(nose, x0 + 0.15, "%.0f deg: the nose too" % deg)
		assert_lt(absf(c.get_kart_position().y), 0.1, "%.0f deg: on the ground" % deg)
		if deg <= 2.0:
			assert_gt(after, 118.0 * 0.85, "%.0f deg: a graze keeps the speed" % deg)
		elif deg >= 10.0:  # 2.2: a crash slows you down
			assert_lt(after, 118.0 * 0.75, "%.0f deg: a crash costs speed" % deg)
		if deg <= 10.0:
			assert_lt(rad_to_deg(absf(c.heading)), 3.0, "%.0f deg: straightened along the wall" % deg)
		if deg >= 89.0:
			assert_lt(after, 6.0, "head-on stops you")
		print("  wall at %2.0f deg, 425 km/h: %.0f km/h after, hull %.2f m from the wall at the closest" % [deg, after * 3.6, x0 - past])

func test_a_curved_barrier_made_of_panels_guides_the_car() -> void:
	RedlineCourse.flat(world)
	var r := 160.0  # a left bend: the outer barrier, 4 m panels
	var prev := Vector3(8, 0, 400)
	for k in 90:
		var a := deg_to_rad(k * 1.5)
		var p := Vector3(8.0 - r + r * cos(a), 0, -r * sin(a))
		RedlineCourse.wall(world, prev, p)
		prev = p
	var c := await _fast("kitsura_r", Vector3(0, 0, 150), 70.0)
	var outside := -INF
	for i in 420:
		await RedlineCourse.drive(self, c, _gas(), 1)
		var p := c.get_kart_position()
		if p.z < 0.0:
			outside = maxf(outside, Vector2(p.x - (8.0 - r), p.z).length() - r)
	assert_lt(outside, -0.7, "kept inside")
	assert_gt(absf(rad_to_deg(c.heading)), 40.0, "led round the bend without steering")
	assert_gt(c.get_speed(), 25.0, "without being stopped (%.0f km/h)" % (c.get_speed() * 3.6))

func test_nose_against_a_wall_drives_off() -> void:
	RedlineCourse.flat(world)
	RedlineCourse.wall(world, Vector3(-60, 0, -30), Vector3(60, 0, -30))
	var c := await _fast("brisk_rs", Vector3.ZERO, 30.0)
	await RedlineCourse.drive(self, c, _gas(), 60)
	assert_lt(c.get_speed(), 12.0)
	await RedlineCourse.drive(self, c, _gas(0.6), 150)
	assert_gt(c.get_speed(), 5.0, "gas and a bit of steering gets you going again")
	assert_lt(c.get_kart_position().z, 5.0)
	c.queue_free()
	c = await _fast("brisk_rs", Vector3(20, 0, 0), 30.0)
	await RedlineCourse.drive(self, c, _gas(), 40)
	await RedlineCourse.drive(self, c, InputFrame.make(-1.0), 120)
	assert_lt(c.get_speed(), -4.0, "and reverse works")
	assert_eq(c.gear, -1)

# ---------------------------------------------------------------- other cars

func test_side_by_side_shove() -> void:
	RedlineCourse.flat(world)
	var a := await _fast("brisk_rs", Vector3.ZERO, 50.0)
	var b := RedlineCourse.car(world, "solenne_w16", Vector3(2.6, 0, a.get_kart_position().z))
	RedlineCourse.rolling(b, a.get_speed())
	var hits: Array[RedlineCar] = []
	a.car_hit.connect(func(o: RedlineCar, _s: float) -> void: hits.append(o))
	var closest := INF
	b.set_input(InputFrame.make(0.4, -0.35))
	for i in 90:
		await RedlineCourse.drive(self, a, InputFrame.make(0.5), 1)
		var d := b.get_kart_position() - a.get_kart_position()
		if absf(d.z) < 3.0:
			closest = minf(closest, absf(d.x))
	assert_gt(hits.size(), 0, "they touched")
	print("  closest %.3f m" % closest)
	assert_gt(closest, 1.7, "hulls don't overlap")
	assert_lt(a.get_kart_position().x, -0.5, "the light car is shoved aside")
	for c: RedlineCar in [a, b]:
		assert_lt(absf(rad_to_deg(c.slip)), 20.0, "no spin")
		assert_lt(absf(c.get_kart_position().y), 0.05, "nobody climbs")
		assert_gt(c.get_speed(), 35.0)

func test_rear_end_and_t_bone_dont_launch_anyone() -> void:
	RedlineCourse.flat(world)
	var front := await _fast("tanuki_s", Vector3(0, 0, -40), 30.0)
	front.set_input(InputFrame.make(0.3))
	var back := RedlineCourse.car(world, "solenne_w16", Vector3(0.4, 0, 0))
	RedlineCourse.rolling(back, 90.0)
	var parked := RedlineCourse.car(world, "brisk_rs", Vector3(300, 0, -80), PI * 0.5)
	var ram := RedlineCourse.car(world, "roadhammer_440", Vector3(300, 0, 0))
	RedlineCourse.rolling(ram, 70.0)
	back.set_input(_gas())
	ram.set_input(_gas())
	var high := 0.0
	var overlap := INF
	for i in 120:
		await physics_frames(1)
		for c: RedlineCar in [front, back, parked, ram]:
			high = maxf(high, absf(c.get_kart_position().y))
			assert_lt(c.get_velocity().length(), 105.0, "no slingshot")
		if absf(front.get_kart_position().x - back.get_kart_position().x) < 1.5:
			overlap = minf(overlap, front.get_kart_position().distance_to(back.get_kart_position()))
	assert_lt(high, 0.2, "all four stay on the road")
	assert_gt(overlap, 3.9, "solid cars")
	assert_gt(front.get_speed(), 40.0, "the hit car is pushed on")

func test_repeated_runs_are_identical() -> void:
	RedlineCourse.flat(world)
	RedlineCourse.wall(world, Vector3(30, 0, 100), Vector3(30, 0, -900))
	var ends: Array[Vector3] = []
	for run in 2:
		var c := await _fast("falcata_v10", Vector3.ZERO, 60.0)
		for i in 200:
			await RedlineCourse.drive(self, c, InputFrame.make(1.0, sin(i * 0.05), i % 90 > 50, i > 100), 1)
		ends.append(c.get_kart_position())
		c.free()
		await physics_frames(2)
	assert_lt(ends[0].distance_to(ends[1]), 0.001, "deterministic")

## Every car, thumbs mashed at random, on a hilly banked road between two barriers. The crests throw a car
## as high as its speed says (v * slope, squared, over 2 g), so the barriers are taller than the fastest can jump.
func test_mashed_inputs_never_leave_the_road() -> void:
	const HALF := 11.0
	const TALL := 24.0
	var height := func(s: float) -> float: return 7.0 * (1.0 - cos(maxf(s, 0.0) * TAU / 260.0))
	var bank := func(s: float) -> float: return 14.0 * sin(maxf(s, 0.0) * TAU / 700.0)
	RedlineCourse.road(world, 3600.0, HALF * 2.0 + 2.0, height, bank)
	for side: float in [-HALF, HALF]:
		var last := Vector3.INF
		for i in 900:
			var s := i * 4.0 - 20.0
			var b := deg_to_rad(float(bank.call(s)))
			var p := Vector3(side * cos(b), float(height.call(s)) - side * sin(b) - 0.2, -s)
			if last != Vector3.INF:
				RedlineCourse.wall(world, last, p, TALL)
			last = p
	for x: float in [18.0, -3500.0]:
		RedlineCourse.wall(world, Vector3(-20, -5, x), Vector3(20, -5, x), 40.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var cars: Array[RedlineCar] = []
	for spec in RedlineCars.cars():
		var at := Vector3((cars.size() % 4) * 4.0 - 6.0, 0.0, -(cars.size() / 4) * 8.0)
		at.y = float(height.call(-at.z)) - at.x * tan(deg_to_rad(float(bank.call(-at.z)))) + 0.1  # on the road, however long the grid is
		cars.append(RedlineCourse.car(world, str(spec.id), at))
	await physics_frames(10)
	for c in cars:
		c.set_input(InputFrame.make(1.0))
	var hits: Array[int] = [0]
	for c in cars:
		c.wall_hit.connect(func(_s: float) -> void: hits[0] += 1)
	var top := 0.0
	var worst_slip := 0.0
	for i in 60 * 30:
		for c in cars:
			if rng.randf() < 0.04:
				c.set_input(InputFrame.make(1.0 if rng.randf() < 0.85 else -1.0, rng.randf_range(-1.0, 1.0), rng.randf() < 0.3, rng.randf() < 0.4))
			c.nitro = maxf(c.nitro, 0.3)
		await physics_frames(1)
		for c in cars:
			var p := c.get_kart_position()
			var s := -p.z
			var b := deg_to_rad(float(bank.call(s)))
			var up := p.y - (float(height.call(s)) - p.x * tan(b))
			top = maxf(top, c.get_velocity().length())
			worst_slip = maxf(worst_slip, absf(c.slip))
			if absf(p.x) > HALF or up < -0.4 or up > TALL or not p.is_finite():
				fail("%s left the road at tick %d: %s, %.1f m above it" % [c.spec.id, i, p, up])
				return
	assert_gt(hits[0], 20, "the barriers were used")
	assert_lt(top, 150.0)
	print("  mash: %d wall hits, top %.0f km/h, worst slide %.0f deg" % [hits[0], top * 3.6, rad_to_deg(worst_slip)])
