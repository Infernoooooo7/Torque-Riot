extends TestCase
## 2.3: the race moves. Nitro is lit with a tap and burns by itself; a second tap makes it stronger, much
## stronger inside the mark, and with a full tank it is a blast that wrecks whoever it touches. Two quick
## taps on drift spin the car round on the road. Wrecked cars are put back; the wrecker gets nitro.

const RAMP_FROM := 200.0

var world: Node3D

func before_each() -> void:
	world = RedlineCourse.world(self)
	RedlineCourse.flat(world)

func after_each() -> void:
	world.queue_free()

func _car(kmh: float, pos: Vector3 = Vector3.ZERO, tank: float = 1.0, id: String = "falcata_v10") -> RedlineCar:
	var c := RedlineCourse.car(world, id, pos)
	await physics_frames(3)
	RedlineCourse.rolling(c, kmh / 3.6)
	c.nitro = tank
	return c

func _tap(c: RedlineCar, wait: int = 3) -> void:
	await RedlineCourse.drive(self, c, InputFrame.make(1.0, 0.0, false, true), 2)
	await RedlineCourse.drive(self, c, InputFrame.make(1.0), wait)

# ---------------------------------------------------------------- nitro

func test_one_tap_burns_until_the_tank_is_empty() -> void:
	var c := await _car(150.0, Vector3.ZERO, 0.5)
	await _tap(c, 30)
	assert_true(c.nitro_active, "still burning with the thumb off")
	assert_eq(c.nitro_level, RedlineCar.BURN)
	await RedlineCourse.drive(self, c, InputFrame.make(1.0), int(c.stats.nitro_capacity * 60.0))
	assert_false(c.nitro_active)
	assert_lt(c.nitro, 0.1)

func test_brake_and_drift_put_it_out() -> void:
	var c := await _car(150.0)
	await _tap(c, 10)
	await RedlineCourse.drive(self, c, InputFrame.make(-1.0), 2)
	assert_false(c.nitro_active, "brakes")
	assert_gt(c.nitro, 0.8, "what is left stays in the tank")
	await _tap(c, 10)
	assert_true(c.nitro_active)
	await RedlineCourse.drive(self, c, InputFrame.make(1.0, 1.0, true), 6)
	assert_true(c.is_drifting())
	assert_false(c.nitro_active, "a slide saves it up again")
	await RedlineCourse.drive(self, c, InputFrame.make(1.0, 1.0, true, true), 3)
	assert_true(c.nitro_active, "lighting it ends the slide")
	assert_false(c.is_drifting())

func test_the_second_tap_inside_the_mark_is_the_strong_one() -> void:
	var speeds := {}
	for when: String in ["never", "early", "mark"]:
		var c := await _car(200.0, Vector3.ZERO, 0.8)
		await _tap(c, 10)
		var mark := c.nitro_mark()
		assert_gt(mark.y, mark.x, "there is a mark")
		assert_lt(mark.y, c.nitro, "still ahead")
		if when == "mark":
			while c.nitro > (mark.x + mark.y) * 0.5:
				await physics_frames(1)
		if when != "never":
			await _tap(c, 1)
			assert_eq(c.nitro_level, RedlineCar.SURGE if when == "mark" else RedlineCar.HOT)
			assert_eq(c.nitro_mark(), Vector2.ZERO, "one chance a burn")
		var top := 0.0
		for i in 240:
			await RedlineCourse.drive(self, c, InputFrame.make(1.0), 1)
			top = maxf(top, c.get_speed())
		speeds[when] = top * 3.6
		c.queue_free()
	print("  200 km/h and 0.8 of a tank: %s" % [speeds])
	assert_gt(speeds["mark"], speeds["never"] + 12.0)
	assert_gt(speeds["mark"], speeds["early"] + 6.0, "timing is worth it")

func test_a_full_tank_and_two_quick_taps_is_the_blast() -> void:
	var c := await _car(200.0)
	await _tap(c, 5)
	await _tap(c, 1)
	assert_eq(c.nitro_level, RedlineCar.BLAST)
	var ticks := 0
	while c.nitro_active and ticks < 600:
		await RedlineCourse.drive(self, c, InputFrame.make(1.0), 1)
		ticks += 1
	assert_lt(ticks / 60.0, c.stats.nitro_capacity * 0.75, "short")
	var almost := await _car(200.0, Vector3(30, 0, 0), 0.9)
	await _tap(almost, 5)
	await _tap(almost, 1)
	assert_eq(almost.nitro_level, RedlineCar.HOT, "not with less than a full tank")

func test_a_long_slide_pays_more_and_more() -> void:
	var c := await _car(180.0, Vector3.ZERO, 0.0, "tanuki_s")
	var got: Array[float] = []
	for part in 2:
		var before := c.nitro
		await RedlineCourse.drive(self, c, InputFrame.make(1.0, 0.8, true), 90)
		got.append(c.nitro - before)
	print("  first 1.5 s of a slide: %.2f, the next: %.2f" % got)
	assert_gt(got[1], got[0] * 1.2)

# ---------------------------------------------------------------- the ground spin

func _whirl(c: RedlineCar, steer: float = 0.0) -> void:
	await RedlineCourse.drive(self, c, InputFrame.make(1.0, steer, true), 3)
	await RedlineCourse.drive(self, c, InputFrame.make(1.0, steer), 4)
	await RedlineCourse.drive(self, c, InputFrame.make(1.0, steer, true), 2)
	c.set_input(InputFrame.make(1.0, steer))

func test_two_quick_taps_on_drift_spin_the_car_round() -> void:
	var c := await _car(200.0, Vector3.ZERO, 0.2)
	var landed: Array = []
	var paid: Array[float] = [0.0]
	c.stunt_landed.connect(func(kind: int, turns: int) -> void: landed.append([kind, turns]))
	c.nitro_gained.connect(func(why: StringName, n: float) -> void: paid[0] += n if why == RedlineCar.GAIN_STUNT else 0.0)
	await _whirl(c)
	assert_eq(c.stunt, RedlineCar.STUNT_WHIRL)
	var most := 0.0
	for i in 90:
		most = maxf(most, absf(c.stunt_angle()))
		await physics_frames(1)
	assert_gt(most, TAU * 0.9)
	assert_eq(landed, [[RedlineCar.STUNT_WHIRL, 1]])
	assert_gt(paid[0], 0.05)
	assert_lt(absf(c.get_kart_position().x), 1.0, "straight on")
	assert_gt(c.get_speed() * 3.6, 185.0, "and hardly slower")
	await RedlineCourse.drive(self, c, InputFrame.make(1.0, 0.0, true), 20)
	await RedlineCourse.drive(self, c, InputFrame.make(1.0), 40)
	await RedlineCourse.drive(self, c, InputFrame.make(1.0, 0.0, true), 5)
	assert_eq(c.stunt, 0, "two slow presses are no spin")

func test_spinning_into_a_ramp_goes_on_in_the_air() -> void:
	world.add_child(RedlineRamps.body([Transform3D(Basis.IDENTITY, Vector3(0, 0, -RAMP_FROM))]))
	var c := await _car(270.0, Vector3.ZERO, 0.0)
	var landed: Array = []
	c.stunt_landed.connect(func(kind: int, turns: int) -> void: landed.append([kind, turns]))
	while c.get_kart_position().z > -RAMP_FROM + 14.0:
		await RedlineCourse.drive(self, c, InputFrame.make(1.0), 1)
	await _whirl(c)
	for i in 200:
		await physics_frames(1)
		if not landed.is_empty():
			break
	assert_eq(landed.size(), 1)
	assert_eq(landed[0][0], RedlineCar.STUNT_SPIN)
	assert_gt(int(landed[0][1]), 1, "more than the one on the ground")

func test_a_twisted_ramp_rolls_the_car_by_itself() -> void:
	var turns := {}
	for kmh: float in [230.0, 380.0]:
		var w := RedlineCourse.world(self)
		w.position = Vector3(0, 0, 0)
		world.add_child(RedlineRamps.body([Transform3D(Basis.IDENTITY, Vector3(kmh, 0, -RAMP_FROM))], 1))
		var c := await _car(kmh, Vector3(kmh, 0, 0), 0.0)
		var done: Array = []
		c.stunt_landed.connect(func(kind: int, n: int) -> void: done.append([kind, n]))
		for i in 500:
			await RedlineCourse.drive(self, c, InputFrame.make(1.0 if c.get_speed() * 3.6 < kmh else 0.0), 1)
			if not done.is_empty():
				break
		assert_eq(done.size(), 1, "%d km/h: hands off" % kmh)
		if done.is_empty():
			return
		assert_eq(done[0][0], RedlineCar.STUNT_ROLL)
		assert_lt(absf(c.get_kart_position().x - kmh), 3.5, "comes down where it was aimed")
		turns[kmh] = done[0][1]
		c.queue_free()
		w.queue_free()
	assert_gt(turns[380.0], turns[230.0], "faster is more")

# ---------------------------------------------------------------- wrecks

func test_a_wrecked_car_flies_and_cannot_be_driven() -> void:
	var c := await _car(200.0)
	c.wreck(1)
	assert_true(c.is_wrecked())
	var high := 0.0
	for i in 40:
		await RedlineCourse.drive(self, c, InputFrame.make(1.0, 1.0, true, true), 1)
		high = maxf(high, c.get_kart_position().y)
	assert_gt(high, 0.4, "thrown up")
	assert_false(c.nitro_active)
	assert_lt(c.get_speed() * 3.6, 200.0)
	c.respawn_at(Vector3.ZERO, 0.0)
	assert_false(c.is_wrecked())

func _duel(plan: Callable) -> Dictionary:
	var s := MatchSession.new()
	add_child(s)
	var look := {RedlineCars.LOOK_KEY: {"car": "falcata_v10"}}
	s.setup(true, {"mode": Redline.MODE, "track": "neon_bay", "bots": 0, "seed": 4, "race_laps": 1, "weather": "clear"},
		{1: {"name": "Me", "look": look}, 2: {"name": "Them", "look": look}})
	CombatHarness.script_local_input(s)
	while not (s.mode as RaceMode).go:
		await physics_frames(1)
	var log: Array = []
	s.event_applied.connect(func(kind: String, a: Array) -> void:
		if kind in ["car_wreck", "car_reset"]:
			log.append([kind, a.duplicate()]))
	var mine := s.local_kart_id
	var other: int = s.karts.keys().filter(func(id: int) -> bool: return id != mine)[0]
	var path := (s.arena as RedlineTrack).path
	for id: int in [mine, other]:  # nose to tail on the first straight
		var at := 60.0 if id == mine else 68.0
		(s.karts[id] as RedlineCar).respawn_at(path.surface_point(at, 0.0), path.heading_at(at))
	await physics_frames(2)
	RedlineCourse.rolling(s.karts[mine], 55.0)
	RedlineCourse.rolling(s.karts[other], 48.0)
	(s.karts[mine] as RedlineCar).nitro = 1.0
	for n in 200:
		s.host_set_frame(mine, plan.call(n))
		s.host_set_frame(other, InputFrame.make(0.5))
		await physics_frames(1)
	var out := {"log": log, "me": mine, "them": other, "wrecks": int((s.mode as RedlineMode).result_for(mine).get("wrecks", 0))}
	s.queue_free()
	await physics_frames(2)
	return out

func test_the_blast_wrecks_and_pays() -> void:
	var r := await _duel(func(n: int) -> InputFrame: return InputFrame.make(1.0, 0.0, false, n % 8 < 3 and n < 14))
	var log: Array = r["log"]
	assert_gt(log.size(), 1, "wrecked, then set back: %s" % [log])
	if log.size() > 1:
		assert_eq(log[0][0], "car_wreck")
		assert_eq([log[0][1][0], log[0][1][1]], [r["them"], r["me"]], "victim, wrecker")
		assert_eq(log[1], ["car_reset", [r["them"], RedlineMode.WRECKED]])
	assert_eq(r["wrecks"], 1)

func test_a_plain_bump_wrecks_nobody() -> void:
	var r := await _duel(func(_n: int) -> InputFrame: return InputFrame.make(1.0))
	assert_eq(r["log"], [])
