extends TestCase
## M4-10: holder's personal countdown ticks only while holding; holder 15% slower and marked; any
## hit drops it; first to zero wins, else lowest remaining at time-up.

func _setup(extra: Dictionary = {}) -> MatchSession:
	var settings := {"mode": "beacon_hold"}
	settings.merge(extra, true)
	return CombatHarness.session(self, settings)

func test_pickup_countdown_slow_and_drop_on_hit() -> void:
	var s := _setup()
	var m := s.mode as BeaconHold
	var bp := m.beacon_pos
	var a := CombatHarness.kart(s, bp + Vector3(0, 0, 10), 0.0, "A")  # 10 m south, facing the beacon (-Z)
	var b := CombatHarness.kart(s, bp + Vector3(0, 0, 25), 0.0, "B")
	await physics_frames(5)
	await CombatHarness.frames(self, s, a, InputFrame.make(0.7), 70)
	assert_eq(m.holder, a, "drove over the beacon and picked it up")
	assert_true(s.arena.find_child("Beacon", true, false).get_parent() == s.karts[a].visual, "holder is marked")
	var c0: float = m.countdowns[a]
	await CombatHarness.frames(self, s, a, InputFrame.make(1.0), 120)
	assert_near(m.countdowns[a], c0 - 2.0, 0.15, "countdown runs while holding")
	assert_eq(m.countdowns[b], s.mode.def.beacon_countdown, "others' countdowns don't run")
	assert_near(s.karts[a].speed_mult, 0.85, 0.001, "holder 15% slower")
	assert_lt(s.karts[a].get_speed(), s.karts[a].tuning.max_speed * 0.85 + 0.2, "capped while holding")
	s.combat.try_hit(a, b, s.karts[b].get_kart_position())
	await physics_frames(2)
	assert_eq(m.holder, -1, "any hit drops it")
	var frozen: float = m.countdowns[a]
	await physics_frames(45)  # within the 1 s re-grab cooldown
	assert_eq(m.holder, -1, "can't re-grab it instantly")
	assert_eq(m.countdowns[a], frozen, "stops when dropped")

func test_first_to_zero_wins() -> void:
	var s := _setup()
	s.mode.def.beacon_countdown = 1.5  # short countdown for the test (mode data copy)
	var m := s.mode as BeaconHold
	var a := CombatHarness.kart(s, m.beacon_pos + Vector3(0, 0, 6), 0.0, "A")
	var ends := CombatHarness.count_events(s, "round_end")
	await physics_frames(5)
	await CombatHarness.frames(self, s, a, InputFrame.make(0.6), 60)
	await physics_frames(150)
	assert_eq(ends.size(), 1, "round over")
	assert_eq(s.mode.winner_id(), a)

func test_time_up_lowest_remaining_wins() -> void:
	var s := _setup({"round_time": 4.0})
	var m := s.mode as BeaconHold
	var a := CombatHarness.kart(s, m.beacon_pos + Vector3(0, 0, 6), 0.0, "A")
	CombatHarness.kart(s, m.beacon_pos + Vector3(0, 0, 30), 0.0, "B")
	await physics_frames(5)
	await CombatHarness.frames(self, s, a, InputFrame.make(0.6), 60)
	await physics_frames(int(3.5 * 60))
	assert_true(s.mode.over)
	assert_eq(s.mode.winner_id(), a, "A held it longest")
