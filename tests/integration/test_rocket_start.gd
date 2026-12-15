extends TestCase
## 1.0.21: rocket starts. Hold the gas once the countdown shows "1" (the last second before GO) and the
## car launches off the line. Press it earlier, during "3" or "2", and the wheels spin: the car sits for
## a moment at GO. Hard bots nail their starts; other bots start as before.

func _init() -> void:
	timeout_s = 300.0

func _until_left(race: RaceMode, left: float) -> void:
	while race.countdown_left > left and not race.go:
		await physics_frames(1)

func _until_go(race: RaceMode) -> void:
	while not race.go:
		await physics_frames(1)

func _session() -> Array:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var t := s.arena as RaceTrack
	var me := s.host_add_kart(1, "Me", t.get_spawn_points()[0], t.spawn_heading(0))
	CombatHarness.script_local_input(s)
	return [s, me, s.mode as RaceMode]

func test_a_timed_press_launches_the_car() -> void:
	var r := _session()
	var s: MatchSession = r[0]
	var race: RaceMode = r[2]
	var rockets := CombatHarness.count_events(s, "race_rocket")
	await _until_left(race, race.def.race_rocket_window * 0.6)
	s.host_set_frame(r[1], InputFrame.make(1.0))
	await _until_go(race)
	await physics_frames(3)
	var k := s.karts[r[1]] as Kart
	assert_eq(rockets.size(), 1, "a rocket start")
	assert_gt(k.get_speed(), race.def.race_rocket_speed * 0.8, "off the line at %.1f m/s" % k.get_speed())
	s.queue_free()

func test_pressing_too_early_spins_the_wheels() -> void:
	var r := _session()
	var s: MatchSession = r[0]
	var race: RaceMode = r[2]
	var spins := CombatHarness.count_events(s, "race_wheelspin")
	await _until_left(race, race.def.race_countdown - 0.5)  # during the "3"
	s.host_set_frame(r[1], InputFrame.make(1.0))
	await _until_go(race)
	await physics_frames(int(race.def.race_wheelspin_s * 60.0 * 0.6))
	var k := s.karts[r[1]] as Kart
	assert_eq(spins.size(), 1, "wheelspin")
	assert_lt(k.get_speed(), 1.0, "sitting on the line (%.1f m/s)" % k.get_speed())
	await physics_frames(int(race.def.race_wheelspin_s * 60.0) + 30)
	assert_gt(k.get_speed(), 5.0, "then away")
	s.queue_free()

func test_pressing_at_go_is_an_ordinary_start() -> void:
	var r := _session()
	var s: MatchSession = r[0]
	var race: RaceMode = r[2]
	var rockets := CombatHarness.count_events(s, "race_rocket")
	var spins := CombatHarness.count_events(s, "race_wheelspin")
	await _until_go(race)
	s.host_set_frame(r[1], InputFrame.make(1.0))
	await physics_frames(3)
	assert_eq(rockets.size() + spins.size(), 0, "neither")
	assert_lt((s.karts[r[1]] as Kart).get_speed(), race.def.race_rocket_speed * 0.5, "an ordinary pull-away")
	s.queue_free()

func test_hard_bots_launch_and_other_bots_start_as_before() -> void:
	for diff: String in ["hard", "normal"]:
		var s := MatchSession.new()
		add_child(s)
		s.setup(true, {"mode": "race", "bots": 3, "bot_difficulty": diff, "seed": 5, "race_laps": 3}, {})
		var rockets := CombatHarness.count_events(s, "race_rocket")
		var spins := CombatHarness.count_events(s, "race_wheelspin")
		await _until_go(s.mode as RaceMode)
		await physics_frames(2)
		assert_eq(spins.size(), 0, "%s bots never spin" % diff)
		assert_eq(rockets.size(), 3 if diff == "hard" else 0, "%s bots: rockets %d" % [diff, rockets.size()])
		s.queue_free()
		await physics_frames(2)

func test_the_hud_explains_it_during_the_countdown() -> void:
	var r := _session()
	var s: MatchSession = r[0]
	var hud := s.create_presentation(false)
	await physics_frames(5)
	assert_true(hud.race_panel.wrong_way_label.text.contains("ROCKET"), "a hint (%s)" % hud.race_panel.wrong_way_label.text)
	await _until_go(r[2])
	await physics_frames(int(RacePanel.GO_SHOW * 60.0) + 10)
	assert_false(hud.race_panel.wrong_way_label.text.contains("ROCKET"), "gone once racing")
	s.queue_free()
