extends TestCase
## Race mode R1 (0.12.0): countdown, laps through key checkpoints (no cheating by reversing over the
## line), live positions, respawn at the last checkpoint, finish order. Driven by InputFrames only.

func _init() -> void:
	timeout_s = 600.0

func _race(extra: Dictionary = {}) -> MatchSession:
	var x := {"mode": "race", "race_laps": 1}
	x.merge(extra, true)
	return CombatHarness.session(self, x)

func _grid_kart(s: MatchSession, slot: int, kart_name: String) -> int:
	var t := s.arena as RaceTrack
	return CombatHarness.kart(s, t.get_spawn_points()[slot], t.spawn_heading(slot), kart_name)

func _wait_go(s: MatchSession) -> void:
	var race := s.mode as RaceMode
	var n := 0
	while not race.go and n < 600:
		await physics_frames(1)
		n += 1

func test_race_runs_on_a_track_and_counts_down() -> void:
	var s := _race()
	assert_true(s.arena is RaceTrack, "race mode builds a circuit")
	assert_true(s.mode is RaceMode)
	var k := _grid_kart(s, 0, "A")
	var p0: Vector3 = (s.karts[k] as Kart).get_kart_position()
	s.host_set_frame(k, InputFrame.make(1.0))
	var counts := CombatHarness.count_events(s, "race_count")
	await physics_frames(int((s.mode.def.race_countdown - 0.5) * 60.0))
	assert_lt((s.karts[k] as Kart).get_kart_position().distance_to(p0), 0.5, "held on the grid during the countdown")
	assert_false((s.mode as RaceMode).go)
	await _wait_go(s)
	assert_eq(counts.size(), 3, "3, 2, 1")
	await physics_frames(60)
	assert_gt((s.karts[k] as Kart).get_kart_position().distance_to(p0), 3.0, "away after GO")
	s.queue_free()

func test_reversing_over_the_line_does_not_count_a_lap() -> void:
	var s := _race({"race_laps": 2})
	var k := _grid_kart(s, 0, "A")
	var laps := CombatHarness.count_events(s, "race_lap")
	await _wait_go(s)
	var race := s.mode as RaceMode
	await CombatHarness.frames(self, s, k, InputFrame.make(1.0), 90)  # over the line
	assert_true(race.state(k)["started"], "crossed the start line")
	await CombatHarness.frames(self, s, k, InputFrame.make(-1.0), 240)  # back over it
	await CombatHarness.frames(self, s, k, InputFrame.make(1.0), 150)  # and forward again
	assert_eq(laps.size(), 0, "no lap for wiggling over the line")
	assert_eq(int(race.state(k)["laps"]), 0)
	assert_lt(race.progress(k), 120.0, "progress not inflated")
	s.queue_free()

func test_bot_finishes_and_beats_a_parked_kart() -> void:
	var s := _race({"bots": 1, "sidearm": false})
	var parked := _grid_kart(s, 7, "Parked")
	var finish := CombatHarness.count_events(s, "race_finish")
	var ended := CombatHarness.count_events(s, "round_end")
	await _wait_go(s)
	var race := s.mode as RaceMode
	var bot := -1
	for id: int in s.karts:
		if id != parked:
			bot = id
	var n := 0
	while finish.is_empty() and n < 60 * 120:
		await physics_frames(1)
		n += 1
	assert_eq(finish.size(), 1, "the bot finished one lap in %.0f s" % (n / 60.0))
	assert_eq(int(finish[0][0]), bot)
	assert_eq(int(finish[0][1]), 1, "1st place")
	assert_eq(race.positions()[0], bot, "leads the live order")
	var g := 0
	while ended.is_empty() and g < int((s.mode.def.race_finish_grace + 2.0) * 60.0):
		await physics_frames(1)
		g += 1
	assert_eq(ended.size(), 1, "race ends after the grace period")
	var rows: Array = ended[0][0]
	assert_eq(int(rows[0][0]), bot, "finisher ranks first")
	assert_gt(int(rows[0][2]), int(rows[1][2]), "more race points")
	s.queue_free()

func test_smashed_kart_respawns_at_its_last_checkpoint() -> void:
	var s := _race({"race_laps": 3})
	var k := _grid_kart(s, 0, "A")
	var t := s.arena as RaceTrack
	var respawns := CombatHarness.count_events(s, "respawn")
	await _wait_go(s)
	await CombatHarness.frames(self, s, k, InputFrame.make(1.0), 200)
	var race := s.mode as RaceMode
	var s_before := float(race.state(k)["s"])
	assert_gt(s_before, 20.0, "drove down the track")
	for i in s.combat.hull(k).plates:
		s.combat.try_hit(k, -1, (s.karts[k] as Kart).get_kart_position() + Vector3(0, 0, 2))
	s.host_set_frame(k, InputFrame.new())
	var n := 0
	while respawns.is_empty() and n < 600:
		await physics_frames(1)
		n += 1
	assert_eq(respawns.size(), 1, "respawned")
	assert_lt(n / 60.0, s.mode.def.respawn_time + 0.5, "quickly (%.1f s)" % (n / 60.0))
	var pos: Vector3 = respawns[0][1]
	var idx := t.path.closest(pos)
	var s_at := t.path.dist_of(idx)
	assert_true(s_at <= s_before + 1.0 and s_at >= s_before - t.track_def.checkpoint_every - 3.0,
		"at the last checkpoint behind the kart (%.0f vs %.0f)" % [s_at, s_before])
	assert_lt(absf(t.path.lateral(pos, idx)), t.track_def.road_width * 0.5, "on the road")
	var h: float = respawns[0][2]
	assert_gt(Vector3(-sin(h), 0, -cos(h)).dot(t.path.dir_at(s_at)), 0.9, "facing down the track")
	s.queue_free()

func test_live_positions_follow_progress() -> void:
	var s := _race({"race_laps": 2})
	var a := _grid_kart(s, 0, "A")
	var b := _grid_kart(s, 1, "B")
	await _wait_go(s)
	s.host_set_frame(b, InputFrame.make(1.0))
	await physics_frames(150)
	var race := s.mode as RaceMode
	assert_eq(race.positions()[0], b, "the kart that drove leads")
	assert_eq(race.place_of(a), 2)
	s.queue_free()

func test_no_shooting_for_a_moment_after_go() -> void:
	var s := _race({"sidearm": true})
	var a := _grid_kart(s, 2, "A")
	_grid_kart(s, 0, "B")
	var fired := CombatHarness.count_events(s, "fired")
	await _wait_go(s)
	var f := InputFrame.make(0.0, 0.0, false, true)
	s.host_set_frame(a, f)
	await physics_frames(int((s.mode.def.race_weapons_after - 0.5) * 60.0))
	assert_eq(fired.size(), 0, "weapons held just after GO")
	s.host_set_frame(a, InputFrame.new())
	await physics_frames(60)
	await CombatHarness.fire(self, s, a)
	await physics_frames(5)
	assert_gt(fired.size(), 0, "then the guns work")
	s.queue_free()

func test_race_pistol_needs_more_hits_per_plate() -> void:
	var s := _race({"sidearm": true})
	assert_gt(s.combat.chips_per_plate(), CombatSystem.SIDEARM_DEF.count, "the leader isn't shredded by the pack")
	s.queue_free()
	var b := CombatHarness.session(self)
	assert_eq(b.combat.chips_per_plate(), CombatSystem.SIDEARM_DEF.count, "brawls keep the pistol as is")
	b.queue_free()

## 0.12.9: the results show a race table — place, driver, time (winner) / gap / DNF, best lap, points.
func test_race_rows_for_the_results_table() -> void:
	var s := _race({"race_laps": 2})
	var a := _grid_kart(s, 0, "Ana")
	var b := _grid_kart(s, 1, "Bo")
	var c := _grid_kart(s, 2, "Cy")
	s.emit_event("race_lap", [a, 1, 40.0])
	s.emit_event("race_lap", [b, 1, 41.0])
	s.emit_event("race_lap", [a, 2, 39.5])
	s.emit_event("race_finish", [a, 1, 79.5])
	s.emit_event("race_lap", [b, 2, 42.0])
	s.emit_event("race_finish", [b, 2, 83.0])
	s.emit_event("race_pos", [a, b, c])
	var rows := (s.mode as RaceMode).race_rows()
	assert_eq(rows.size(), 3)
	assert_eq(rows[0], [1, "Ana", "1:19.5", "0:39.5", 0], "winner: total time, best lap")
	assert_eq(rows[1][2], "+3.5 s", "second: the gap")
	assert_eq(rows[1][3], "0:41.0")
	assert_eq(rows[2][2], "DNF", "did not finish")
	assert_eq(rows[2][3], "—", "no lap")
	var r: Screen = load("res://src/ui/results_screen.tscn").instantiate()
	r.set("standings", [[a, "Ana", 10], [b, "Bo", 8], [c, "Cy", 6]])
	r.set("race_rows", rows)
	add_child(r)
	await get_tree().process_frame
	var table := r.find_child("RaceTable", true, false) as GridContainer
	assert_true(table != null, "race table on the results")
	var text := ""
	for l: Label in table.find_children("*", "Label", true, false):
		text += l.text + "|"
	assert_true(text.contains("1:19.5") and text.contains("+3.5 s") and text.contains("DNF"), text)
	r.queue_free()
	s.queue_free()
