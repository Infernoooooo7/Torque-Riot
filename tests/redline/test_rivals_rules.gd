extends TestCase
## REDLINE-RULES: start, being set back on the road, wrong way, the finish and the results.

func _init() -> void:
	timeout_s = 90.0

func _race(extra: Dictionary = {}) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	var settings := {"mode": Redline.MODE, "track": "costa_alta", "bots": 0, "seed": 3, "race_laps": 1, "weather": "clear"}
	settings.merge(extra, true)
	s.setup(true, settings, {1: {"name": "Me", "look": {RedlineCars.LOOK_KEY: {"car": "falcata_v10"}}}})
	CombatHarness.script_local_input(s)
	return s

func _go(s: MatchSession) -> void:
	while not (s.mode as RaceMode).go:
		await physics_frames(1)

func _me(s: MatchSession) -> RedlineCar:
	return s.karts[s.local_kart_id] as RedlineCar

func _start(press_at: float) -> Array:
	var s := _race()
	var mode := s.mode as RedlineMode
	var gained: Array = []
	_me(s).nitro_gained.connect(func(why: StringName, _a: float) -> void: gained.append(why))
	while not mode.go:
		s.host_set_frame(s.local_kart_id, InputFrame.make(1.0 if mode.countdown_left <= press_at else 0.0))
		await physics_frames(1)
	s.host_set_frame(s.local_kart_id, InputFrame.make(1.0))
	await physics_frames(20)
	var out := [_me(s).get_speed(), _me(s).nitro, gained.has(RedlineMode.GAIN_START)]
	s.queue_free()
	await physics_frames(2)
	return out

func test_the_start_rewards_timing() -> void:
	var perfect: Array = await _start(0.7)
	var late: Array = await _start(-1.0)
	var early: Array = await _start(2.8)
	print("  after 1/3 s: perfect %.1f m/s, at GO %.1f, too early %.1f" % [perfect[0], late[0], early[0]])
	assert_gt(perfect[0], late[0] + 5.0, "a timed start leaps")
	assert_true(perfect[2], "and fills the tank")
	assert_near(perfect[1] - late[1], RedlineMode.RULES.perfect_nitro, 0.03)
	assert_lt(early[0], late[0], "too early spins the wheels")
	assert_false(late[2])

func test_a_car_out_of_the_world_is_set_back_rolling() -> void:
	var s := _race({"bots": 1})
	await _go(s)
	var t := s.arena as RaceTrack
	var car := _me(s)
	var i := t.path.count() / 3
	car.respawn_at(t.path.positions[i] + t.path.right_at(i) * 40.0 + Vector3.UP * 2.0, 0.5)
	var resets := CombatHarness.count_events(s, "car_reset")
	s.host_set_frame(s.local_kart_id, InputFrame.make(1.0))
	await physics_frames(4)
	assert_eq(resets.size(), 1)
	assert_eq(resets[0][1], RedlineMode.OUT)
	await physics_frames(10)
	var p := car.get_kart_position()
	var k := t.path.closest(p)
	assert_gt(t.wall_gap(p, k), 1.0, "on the road")
	assert_near(p.y, t.path.positions[k].y, 1.0, "at its height")
	assert_gt(car.get_velocity().dot(t.path.dirs[k]), 24.0, "rolling the right way at about 100 km/h")
	assert_true(car.ghost, "nobody can hit it yet")
	assert_eq(car.ball.collision_layer, 0)
	await physics_frames(60 * 3)
	assert_false(car.ghost, "solid again")
	assert_ne(car.ball.collision_layer, 0)
	assert_eq(resets.size(), 1, "once")
	assert_false((s.mode as RedlineMode).result_for(s.local_kart_id)["clean"], "not a clean race any more")
	s.queue_free()

func test_a_stuck_car_is_freed() -> void:
	var s := _race()
	await _go(s)
	var car := _me(s)
	var cage := Node3D.new()
	s.arena.add_child(cage)
	cage.position = car.get_kart_position()
	cage.rotation.y = car.heading
	for k: float in [-1.0, 1.0]:
		RedlineCourse.wall(cage, Vector3(k * 1.4, -1, -4), Vector3(k * 1.4, -1, 4), 4.0)
		RedlineCourse.wall(cage, Vector3(-4, -1, k * 2.8), Vector3(4, -1, k * 2.8), 4.0)
	var resets := CombatHarness.count_events(s, "car_reset")
	s.host_set_frame(s.local_kart_id, InputFrame.make(1.0, 0.2))
	await physics_frames(60 * 3)
	assert_eq(resets.size(), 0, "it gets a moment to free itself")
	await physics_frames(60 * 2)
	assert_gt(resets.size(), 0)
	if not resets.is_empty():
		assert_eq(resets[0][1], RedlineMode.STUCK)
	s.queue_free()

func test_the_reset_button() -> void:
	var s := _race()
	await _go(s)
	await CombatHarness.frames(self, s, s.local_kart_id, InputFrame.make(1.0), 90)
	var resets := CombatHarness.count_events(s, "car_reset")
	await CombatHarness.frames(self, s, s.local_kart_id, InputFrame.make(1.0, 0.0, false, false, true), 15)
	await CombatHarness.frames(self, s, s.local_kart_id, InputFrame.make(1.0), 30)
	assert_eq(resets.size(), 0, "a tap does nothing")
	await CombatHarness.frames(self, s, s.local_kart_id, InputFrame.make(1.0, 0.0, false, false, true), 120)
	assert_eq(resets.size(), 1, "held: once, not again and again")
	assert_eq(resets[0][1], RedlineMode.ASKED)
	s.queue_free()

func test_the_wrong_way_is_called() -> void:
	var s := _race()
	await _go(s)
	var t := s.arena as RaceTrack
	var car := _me(s)
	var i := t.path.count() / 4
	var says := CombatHarness.count_events(s, "wrong_way")
	car.respawn_at(t.path.positions[i], t.path.heading_at(t.path.dists[i]) + PI)
	await CombatHarness.frames(self, s, s.local_kart_id, InputFrame.make(0.6), 100)
	assert_eq(says, [[s.local_kart_id, true]], "driving %.1f m/s along the track" % (s.mode as RedlineMode).traffic.speed[0])
	car.respawn_at(t.path.positions[i], t.path.heading_at(t.path.dists[i]))
	await CombatHarness.frames(self, s, s.local_kart_id, InputFrame.make(0.6), 60)
	assert_eq(says, [[s.local_kart_id, true], [s.local_kart_id, false]], "and called off")
	assert_eq(int((s.mode as RaceMode).state(s.local_kart_id)["laps"]), 0)
	s.queue_free()

func test_the_tow_pulls_once() -> void:
	var s := _race({"bots": 1})
	await _go(s)
	var id := s.local_kart_id
	var car := _me(s)
	assert_eq(s.mode.speed_mult_for(id), 1.0)
	car.drafting = true
	assert_near(s.mode.speed_mult_for(id), 1.04, 0.011, "a few percent, from the car's own slipstream")
	s.queue_free()
