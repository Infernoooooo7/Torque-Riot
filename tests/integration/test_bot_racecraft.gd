extends TestCase
## 1.0.1 (owner: "do what you think is best" on Hard vs Easy): Easy bots were as fast as Hard ones on
## the straights (the throttle cap only scaled acceleration), so a 1-lap race was decided by who got
## shot. Now: Easy's cap is a real top speed, Easy is slower to shoot and chases fewer crates, Hard
## pulls out to pass slower cars. Normal stays exactly as it was.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func _init() -> void:
	timeout_s = 300.0

func test_difficulty_data() -> void:
	var e := BotDifficulty.get_def("easy")
	var n := BotDifficulty.get_def("normal")
	var h := BotDifficulty.get_def("hard")
	assert_lt(e.crate_chance, 0.5, "easy: goes for few crates")
	assert_near(n.crate_chance, 1.0, 0.001, "normal: as before")
	assert_near(h.crate_chance, 1.0, 0.001)
	assert_true(h.overtakes, "hard: overtakes")
	assert_false(n.overtakes, "normal: as before")
	assert_false(e.overtakes)
	assert_gt(e.reaction_s, 1.0, "easy: slow on the trigger")

## Ticks an Easy race bot spends at or climbing past its speed share without a boost pushing it
## (slowing down after a boost pad doesn't count).
func _over_cap_samples() -> Array:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3, "bots": 1, "bot_difficulty": "easy", "sidearm": false, "seed": 7})
	var id: int = s._bots.keys()[0]
	var k: Kart = s.karts[id]
	var cap: float = k.tuning.max_speed * (s._bots[id] as BotDriver).throttle_cap
	var over := 0
	var n := 0
	var prev := 0.0
	for i in 150:  # 25 s
		await physics_frames(10)
		var v := k.get_speed()
		if not k.is_boosting() and v >= prev - 0.05:
			n += 1
			over += 1 if v > cap + 0.8 else 0
		prev = v
	s.queue_free()
	await physics_frames(2)
	return [over, n, cap]

func test_easy_throttle_cap_is_a_top_speed() -> void:
	var r: Array = await _over_cap_samples()
	assert_gt(float(r[1]), 30.0, "enough steady samples")
	assert_lt(float(r[0]), float(r[1]) * 0.05, "easy holds no more than its share of top speed (%d of %d samples over %.1f m/s)" % [r[0], r[1], r[2]])

func test_easy_bots_skip_most_crates() -> void:
	var b := BotDriver.new(PackedVector3Array())
	b.apply_difficulty(BotDifficulty.get_def("easy"))
	var wanted := 0
	for cid in 400:
		b.kart_id = cid % 8
		wanted += 1 if b._wants_crate(cid) else 0
	assert_lt(float(wanted) / 400.0, 0.4, "easy chases about a quarter of crates (%d/400)" % wanted)
	assert_gt(wanted, 40, "but not none")
	var hb := BotDriver.new(PackedVector3Array())
	hb.apply_difficulty(BotDifficulty.get_def("hard"))
	assert_true(hb._wants_crate(7), "hard and normal chase every crate")
