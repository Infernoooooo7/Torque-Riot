extends TestCase
## 1.0.4 race audio: wind that swells while you're tucked into someone's slipstream; gunfire from far away
## heard as a dull distant crack (not the close shot); a whiz when a round passes close by you.

func _init() -> void:
	timeout_s = 300.0

func _go(s: MatchSession) -> void:
	while not (s.mode as RaceMode).go:
		await physics_frames(1)

func test_slipstream_wind_swells_in_a_tow_and_fades_out() -> void:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var t := s.arena as RaceTrack
	var h := t.path.heading_at(20.0)
	var lead := CombatHarness.kart(s, t.path.pos_at(29.0), h, "Leader")
	var me := s.host_add_kart(1, "Me", t.path.pos_at(20.0), h)
	CombatHarness.script_local_input(s)
	var wind := s.find_child("Slipstream", true, false) as SlipstreamSound
	assert_true(wind != null, "the local car has a slipstream wind layer")
	assert_lt(wind.level, 0.01, "silent at the start")
	await _go(s)
	s.host_set_frame(lead, InputFrame.make(1.0))
	s.host_set_frame(me, InputFrame.make(1.0))
	await physics_frames(120)
	assert_gt(wind.level, 0.5, "wind up in the tow (%.2f)" % wind.level)
	s.host_set_frame(me, InputFrame.make(-1.0))  # brake: drop out of the tow
	await physics_frames(120)
	assert_lt(wind.level, 0.1, "fades once out of it (%.2f)" % wind.level)
	s.queue_free()

func test_far_shots_sound_distant() -> void:
	var look := GunLook.for_weapon(&"gun_rifle")
	var near := Juice.shot_layers(look, 10.0)
	assert_true(near.has(look.sound_body) and near.has(look.sound_tail), "close: the full shot + echo")
	var far := Juice.shot_layers(look, Juice.FAR_SHOT + 5.0)
	assert_eq(far, ["shot_far"] as Array[String], "far: only the distant crack")
	assert_true(SfxSynth.NAMES.has("shot_far") and SfxSynth.NAMES.has("whiz"))
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3, "sidearm": true})
	var t := s.arena as RaceTrack
	var h := t.path.heading_at(5.0)
	CombatHarness.kart(s, t.path.pos_at(60.0), h, "Target")
	var shooter := CombatHarness.kart(s, t.path.pos_at(50.0), h, "Shooter")
	s.host_add_kart(1, "Me", t.path.pos_at(2.0), h)  # far behind: ~50 m from the shooter
	s.create_presentation(false)
	CombatHarness.script_local_input(s)
	await _go(s)
	while (s.mode as RaceMode).race_time < s.mode.def.race_weapons_after + 0.1:
		await physics_frames(1)
	Audio.recent_sfx.clear()
	await CombatHarness.fire(self, s, shooter)
	assert_true(Audio.recent_sfx.has("shot_far"), "heard as a distant shot (%s)" % str(Audio.recent_sfx))
	assert_false(Audio.recent_sfx.has("turret_shot"), "not the close-up gunshot")
	s.queue_free()

func test_a_round_passing_close_whizzes() -> void:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var t := s.arena as RaceTrack
	var h := t.path.heading_at(5.0)
	var shooter := CombatHarness.kart(s, t.path.pos_at(5.0), h, "Shooter")
	var me := s.host_add_kart(1, "Me", t.path.pos_at(25.0), h)
	s.create_presentation(false)
	await physics_frames(2)
	var mine := (s.karts[me] as Kart).get_kart_position()
	var side := t.path.right_at(t.path.index_at(25.0))
	var from := (s.karts[shooter] as Kart).get_kart_position() + Vector3.UP * 0.6
	var to := mine + side * 1.5 + (mine - from).normalized() * 20.0 + Vector3.UP * 0.6
	Audio.recent_sfx.clear()
	s.emit_event("shot", [shooter, from, to, CombatSystem.SHOT_MISS])
	await physics_frames(10)
	assert_true(Audio.recent_sfx.has("whiz"), "a near miss whizzes past (%s)" % str(Audio.recent_sfx))
	Audio.recent_sfx.clear()
	s.emit_event("shot", [shooter, from, from + side * 30.0, CombatSystem.SHOT_MISS])
	await physics_frames(10)
	assert_false(Audio.recent_sfx.has("whiz"), "a shot nowhere near: no whiz")
	s.queue_free()
