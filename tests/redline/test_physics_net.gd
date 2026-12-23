extends TestCase
## REDLINE-PHYS: what other phones see (snapshots), a whole race's cars in a session, and the cost.

const DT := 1.0 / 60.0

func _init() -> void:
	timeout_s = 90.0

func test_a_client_sees_tank_nitro_drift_gear_and_tilt() -> void:
	var w := RedlineCourse.world(self)
	RedlineCourse.road(w, 2000.0, 400.0, func(s: float) -> float: return maxf(0.0, s) * 0.05)
	var host := RedlineCourse.car(w, "falcata_v10")
	var seen: RedlineCar = (load(Redline.CAR_SCENE) as PackedScene).instantiate()
	seen.setup_car({"car": "falcata_v10"})
	seen.remote = true
	seen.position = Vector3(0, 0, 50)
	w.add_child(seen)
	seen.ball.collision_layer = 0  # another phone's copy, driven through the same road here
	seen.ball.collision_mask = 0
	var events: Array[String] = []
	seen.nitro_started.connect(func() -> void: events.append("nitro"))
	seen.nitro_ended.connect(func() -> void: events.append("end"))
	await physics_frames(10)
	RedlineCourse.rolling(host, 50.0)
	host.add_nitro(0.5, &"test")
	for i in 240:
		host.set_input(InputFrame.make(-0.1 if i == 180 else 1.0, 0.8 if i < 90 else 0.0, i < 90, i > 120 and i < 180))  # a touch of brake puts it out
		await physics_frames(1)
		var snap := Snapshot.new()
		snap.karts.append(host.to_state(0, 1))
		var k := Snapshot.decode(snap.encode()).karts[0]
		seen.apply_remote_state(k.position, k.velocity, k.rotation, k.flags)
		seen.apply_snapshot_extra(k)
		if i == 80:
			assert_eq(seen.drift_dir, 1)
			assert_near(seen.slip, host.slip, 0.06, "same slide")
		if i == 150:
			assert_true(seen.nitro_active)
			assert_true(seen.is_boosting())
	assert_eq(events, ["nitro", "end"] as Array[String])
	assert_near(seen.nitro, host.nitro, 0.02, "the tank level arrives")
	assert_eq(seen.gear, host.gear, "gear read from the speed")
	assert_near(seen.rpm, host.rpm, 0.05)
	assert_lt(seen.get_kart_position().distance_to(host.get_kart_position()), 2.5)
	assert_near(rad_to_deg(seen.body_basis().y.angle_to(host.body_basis().y)), 0.0, 0.5, "tilted with the road")
	assert_near(absf(angle_difference(seen.heading, host.heading)), 0.0, 0.02)
	w.queue_free()

func test_a_session_race_runs_on_these_cars() -> void:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": "proving_ground", "bots": 5, "seed": 7, "race_laps": 1}, {1: {"name": "Tester"}})
	CombatHarness.script_local_input(s)
	while not (s.mode as RaceMode).go:
		await physics_frames(1)
	await physics_frames(60 * 12)
	var moving := 0
	for id: int in s.karts:
		var c := s.karts[id] as RedlineCar
		if id != s.local_kart_id and (s.mode as RaceMode).progress(id) > 120.0:
			moving += 1
		assert_lt(absf(c.get_kart_position().y), 0.3, "on the road")
	assert_gt(moving, 3, "rivals race")
	var me := s.karts[s.local_kart_id] as RedlineCar
	me.respawn_at(s.arena.get_spawn_points()[0], s.arena.spawn_heading(0))
	await physics_frames(30)
	assert_true(me.grounded, "back on the road after a respawn")
	assert_lt(me.get_speed(), 0.1)
	s.queue_free()

func test_boost_pads_push() -> void:
	var w := RedlineCourse.world(self)
	RedlineCourse.flat(w)
	var c := RedlineCourse.car(w, "brisk_rs")
	await physics_frames(10)
	RedlineCourse.rolling(c, 30.0)
	c.apply_boost(2)
	await RedlineCourse.drive(self, c, InputFrame.make(1.0), 60)
	assert_gt(c.get_speed(), 38.0)
	w.queue_free()

func test_eight_cars_are_cheap() -> void:
	var w := RedlineCourse.world(self)
	RedlineCourse.road(w, 4000.0, 60.0, func(s: float) -> float: return 4.0 * (1.0 - cos(maxf(s, 0.0) * TAU / 400.0)))
	RedlineCourse.wall(w, Vector3(20, 0, 20), Vector3(20, 0, -3900), 20.0)
	var cars: Array[RedlineCar] = []
	for spec in RedlineCars.cars():
		cars.append(RedlineCourse.car(w, str(spec.id), Vector3((cars.size() % 4) * 4.0 - 8.0, 0, (cars.size() / 4) * 9.0)))
	await physics_frames(10)
	for c in cars:
		RedlineCourse.rolling(c, 50.0)
		c.set_physics_process(false)  # ticked by hand below, to time it
	var spent := 0
	var worst := 0
	const TICKS := 600
	var begun := Time.get_ticks_usec()
	for i in TICKS:
		var t0 := Time.get_ticks_usec()
		for c in cars:
			c.set_input(InputFrame.make(1.0, sin(i * 0.03) * 0.3, i % 200 > 150, i % 300 > 250))
			c._physics_process(DT)
		var dt := Time.get_ticks_usec() - t0
		spent += dt
		worst = maxi(worst, dt)
		await physics_frames(1)
	var ms := spent / 1000.0 / TICKS
	print("  8 cars: %.3f ms per tick (worst %.2f), whole headless frame %.3f ms" % [ms, worst / 1000.0,
		(Time.get_ticks_usec() - begun) / 1000.0 / TICKS])
	assert_lt(ms, 3.0, "8 cars per tick")
	w.queue_free()
