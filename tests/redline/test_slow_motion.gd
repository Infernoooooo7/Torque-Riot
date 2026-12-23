extends TestCase
## 2.3: every stunt, and every rival you wreck, plays a moment in slow motion. Alone only: on a LAN
## everybody shares one clock, so there the time runs on and only the camera makes the moment.

var s: MatchSession

func after_each() -> void:
	if is_instance_valid(s):
		s.queue_free()
		await physics_frames(2)
	assert_eq(Engine.time_scale, 1.0, "never left slow")
	Engine.time_scale = 1.0

func _race() -> RedlineSlowMotion:
	s = MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": "neon_bay", "bots": 1, "seed": 3, "race_laps": 1, "weather": "clear"}, {1: {"name": "Me"}})
	CombatHarness.script_local_input(s)
	var fx := RedlineFx.new()
	s.add_child(fx)
	fx.setup(s, null)
	await physics_frames(3)
	return fx.slow_motion


func test_a_stunt_slows_time_a_little_and_gives_it_back() -> void:
	var slow := await _race()
	slow.stunt(RedlineCar.STUNT_ROLL, 1.4)
	var t := 0.0
	var least := 1.0
	for i in 200:
		slow.advance(1.0 / 60.0)
		least = minf(least, Engine.time_scale)
		t += 1.0 / 60.0 if Engine.time_scale < 0.95 else 0.0
	print("  a stunt: down to %.2f for %.2f s" % [least, t])
	assert_lt(least, 0.75)
	assert_gt(least, 0.35, "slight")
	assert_gt(t, 0.4)
	assert_lt(t, 1.6)
	assert_eq(Engine.time_scale, 1.0)

func test_only_my_own_stunts_and_wrecks_count() -> void:
	var slow := await _race()
	var mine := s.local_kart_id
	var other: int = s.karts.keys().filter(func(id: int) -> bool: return id != mine)[0]
	(s.karts[other] as RedlineCar).show_stunt(RedlineCar.STUNT_ROLL, 1, 1, 1.4)
	assert_false(slow.running)
	(s.karts[mine] as RedlineCar).show_stunt(RedlineCar.STUNT_ROLL, 1, 1, 1.4)
	assert_true(slow.running)
	slow.stop()
	s.on_event("car_wreck", [other, mine, 1])
	assert_true(slow.running, "a rival wrecked by me")
	slow.stop()

func test_not_on_a_lan_and_not_with_reduced_motion() -> void:
	var slow := await _race()
	slow.allowed = false
	slow.stunt(RedlineCar.STUNT_ROLL, 1.4)
	for i in 30:
		slow.advance(1.0 / 60.0)
		assert_eq(Engine.time_scale, 1.0)
