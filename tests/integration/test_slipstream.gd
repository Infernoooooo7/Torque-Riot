extends TestCase
## 0.12.8: slipstream (a car tucked in close behind another gains a little top speed after a moment)
## and personal best laps (saved per circuit, NEW LAP RECORD callout, BEST in the race HUD).

func _init() -> void:
	timeout_s = 300.0

func after_each() -> void:
	Prefs.set_value("profile", "best_laps", {})

func _go(s: MatchSession) -> void:
	while not (s.mode as RaceMode).go:
		await physics_frames(1)

func _pair(s: MatchSession, behind: float, side: float) -> Array:
	var t := s.arena as RaceTrack
	var h := t.path.heading_at(20.0)
	var a := CombatHarness.kart(s, t.path.pos_at(20.0 + behind), h, "Leader")
	var b := CombatHarness.kart(s, t.path.pos_at(20.0) + t.path.right_at(t.path.index_at(20.0)) * side, h, "Follower")
	return [a, b]

func test_tucked_in_behind_gains_speed_side_by_side_does_not() -> void:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var p := _pair(s, 9.0, 0.0)
	await _go(s)
	s.host_set_frame(p[0], InputFrame.make(1.0))
	s.host_set_frame(p[1], InputFrame.make(1.0))
	await physics_frames(150)
	var race := s.mode as RaceMode
	assert_gt(race.speed_mult_for(p[1]), 1.0, "follower in the slipstream")
	assert_near(race.speed_mult_for(p[0]), 1.0, 0.001, "the leader gets nothing")
	assert_true(race.drafting(p[1]))
	s.queue_free()
	var s2 := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var q := _pair(s2, 9.0, 5.0)
	await _go(s2)
	s2.host_set_frame(q[0], InputFrame.make(1.0))
	s2.host_set_frame(q[1], InputFrame.make(1.0))
	await physics_frames(150)
	assert_near((s2.mode as RaceMode).speed_mult_for(q[1]), 1.0, 0.001, "5 m to the side: no slipstream")
	s2.queue_free()

func test_slipstream_closes_the_gap() -> void:
	var gaps: Array = []
	for side: float in [0.0, 5.0]:
		var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
		var p := _pair(s, 12.0, side)
		await _go(s)
		s.host_set_frame(p[0], InputFrame.make(1.0))
		s.host_set_frame(p[1], InputFrame.make(1.0))
		await physics_frames(200)
		var t := s.arena as RaceTrack
		var ga := t.path.dist_of(t.path.closest((s.karts[p[0]] as Kart).get_kart_position()))
		var gb := t.path.dist_of(t.path.closest((s.karts[p[1]] as Kart).get_kart_position()))
		gaps.append(ga - gb)
		s.queue_free()
		await physics_frames(2)
	assert_lt(gaps[0], gaps[1] - 0.5, "drafting gains on the leader (gap %.1f vs %.1f m)" % [gaps[0], gaps[1]])

func test_personal_best_laps_are_kept_per_circuit() -> void:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var t := s.arena as RaceTrack
	var me := s.host_add_kart(1, "Me", t.get_spawn_points()[0], t.spawn_heading(0))
	CombatHarness.script_local_input(s)
	var hud := s.create_presentation(false)
	await physics_frames(2)
	s.emit_event("race_lap", [me, 1, 41.5])
	await physics_frames(2)
	assert_near(RacePanel.best_lap(str(t.track_def.id)), 41.5, 0.001, "saved")
	assert_true(hud.popup.text.contains("NEW LAP RECORD"), hud.popup.text)
	s.emit_event("race_lap", [me, 2, 45.0])
	await physics_frames(2)
	assert_near(RacePanel.best_lap(str(t.track_def.id)), 41.5, 0.001, "a slower lap keeps the record")
	assert_true(hud.race_panel.lap_label.text.contains("BEST 0:41.5"), hud.race_panel.lap_label.text)
	assert_eq(RacePanel.best_lap("canopy_run"), 0.0, "per circuit")
	s.queue_free()
