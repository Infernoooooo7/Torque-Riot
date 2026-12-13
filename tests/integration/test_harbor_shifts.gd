extends TestCase
## M4-08 (+ M5-05 wetness): every interval a random enabled Shift is announced 5 s ahead, applies
## its effect and fully reverts; disabled Shifts never fire. Interval shortened to 8 s for the test.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func _run_shift(kind: String) -> Dictionary:
	var s := CombatHarness.session(self, {"shifts": [kind], "shift_interval": 8.0, "round_time": 120.0})
	var k := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "K")
	var log := {"warn": -1, "start": -1, "end": -1, "s": s, "k": k}
	s.event_applied.connect(func(kind2: String, _a: Array) -> void:
		var key := {"shift_warn": "warn", "shift_start": "start", "shift_end": "end"}.get(kind2, "") as String
		if not key.is_empty():
			log[key] = s.tick)
	while int(log["start"]) < 0 and s.tick < 20 * 60:
		await physics_frames(10)
	return log

func _check_timing(log: Dictionary) -> void:
	assert_gt(float(log["warn"]), 0.0, "announced")
	assert_near((int(log["start"]) - int(log["warn"])) / 60.0, 5.0, 0.2, "announced 5 s ahead")

func test_rain_lowers_grip_and_reverts() -> void:
	var log := await _run_shift("rain")
	_check_timing(log)
	var s: MatchSession = log["s"]
	await physics_frames(2)
	assert_near(s.karts[log["k"]].grip_mult, s.mode.def.rain_grip_mult, 0.001, "wet: lower grip")
	assert_true(s.arena.is_raining())
	assert_gt(s.arena.wetness, 0.5, "wetness raised")
	while int(log["end"]) < 0:
		await physics_frames(30)
	await physics_frames(2)
	assert_eq(s.karts[log["k"]].grip_mult, 1.0, "grip back")
	assert_false(s.arena.is_raining())
	assert_eq(s.arena.wetness, 0.0)

func test_blackout_turns_floodlights_off_then_on() -> void:
	var log := await _run_shift("blackout")
	_check_timing(log)
	var s: MatchSession = log["s"]
	assert_false(s.arena.floodlights_on(), "lights off")
	assert_true(s.karts[log["k"]].visual.find_child("Headlight", true, false).visible, "headlights still on")
	while int(log["end"]) < 0:
		await physics_frames(30)
	assert_near((int(log["end"]) - int(log["start"])) / 60.0, 12.0, 0.2, "12 s blackout")
	assert_true(s.arena.floodlights_on(), "lights back")

func test_fog_thickens_then_clears() -> void:
	var log := await _run_shift("fog")
	_check_timing(log)
	var s: MatchSession = log["s"]
	var base := s.arena._base_fog
	assert_gt(s.arena.fog_density(), base * 2.0, "fog bank")
	while int(log["end"]) < 0:
		await physics_frames(30)
	assert_near(s.arena.fog_density(), base, 0.0001, "cleared")

func test_crane_drop_smashes_karts_in_zone() -> void:
	var log := await _run_shift("crane")
	_check_timing(log)
	var s: MatchSession = log["s"]
	var pts: Array = s.shifts._crane_points
	assert_eq(pts.size(), s.shifts.def.crane_drops, "crush zones marked")
	# A kart parked in the first crush zone (spawn setup) gets smashed when the container lands.
	var victim := CombatHarness.kart(s, pts[0], 0.0, "V")
	var smashes := CombatHarness.count_events(s, "smash")
	await physics_frames(int((s.shifts.def.crane_telegraph + 0.3) * 60))
	var hit := false
	for sm: Array in smashes:
		hit = hit or int(sm[0]) == victim
	assert_true(hit, "kart in the zone smashed")
	while int(log["end"]) < 0:
		await physics_frames(30)
	assert_eq(s.arena.find_children("CraneDrop", "", true, false).size(), 0, "props cleared")

func test_disabled_shifts_never_fire() -> void:
	var s := CombatHarness.session(self, {"shifts": [], "shift_interval": 3.0, "round_time": 60.0})
	var warns := CombatHarness.count_events(s, "shift_warn")
	await physics_frames(12 * 60)
	assert_eq(warns.size(), 0)
