extends TestCase
## Race mode R1 (0.12.0): race HUD — place, lap, lap time, countdown, wrong-way warning, finish.

func _init() -> void:
	timeout_s = 300.0

func test_race_panel_shows_countdown_place_lap_and_wrong_way() -> void:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 2})
	var t := s.arena as RaceTrack
	var me := s.host_add_kart(1, "Me", t.get_spawn_points()[1], t.spawn_heading(1))
	var other := CombatHarness.kart(s, t.get_spawn_points()[0], t.spawn_heading(0), "Rival")
	CombatHarness.script_local_input(s)
	var hud := s.create_presentation(false)
	await physics_frames(5)
	var panel := hud.race_panel
	assert_true(panel != null, "race HUD present in race mode")
	assert_eq(panel.countdown_label.text, "3", "countdown shows 3")
	var race := s.mode as RaceMode
	var n := 0
	while not race.go and n < 600:
		await physics_frames(1)
		n += 1
	await physics_frames(2)
	assert_eq(panel.countdown_label.text, "GO!")
	assert_true(panel.lap_label.text.begins_with("LAP 1/2"), panel.lap_label.text)
	s.host_set_frame(other, InputFrame.make(1.0))
	await physics_frames(int((s.mode.def.race_positions_every + 0.5) * 60.0))
	assert_eq(panel.place_label.text, "P2/2", "behind the rival who drove off")
	assert_eq(hud._timer.text.length() > 0, true)
	# Reverse back down the track: moving against it.
	await CombatHarness.frames(self, s, me, InputFrame.make(-1.0), 180)
	assert_eq(panel.wrong_way_label.text, "WRONG WAY", "warned when driving against the track")
	s.queue_free()

func test_no_race_panel_in_brawl_modes() -> void:
	var s := CombatHarness.session(self)
	var hud := s.create_presentation(false)
	await physics_frames(2)
	assert_true(hud.race_panel == null)
	s.queue_free()

func test_ordinals() -> void:
	assert_eq(RacePanel.ordinal(1), "1st")
	assert_eq(RacePanel.ordinal(2), "2nd")
	assert_eq(RacePanel.ordinal(3), "3rd")
	assert_eq(RacePanel.ordinal(4), "4th")
	assert_eq(RacePanel.ordinal(11), "11th")
	assert_eq(RacePanel.ordinal(21), "21st")
