extends TestCase
## 1.0.14: the standings show the gap of each car to you (- ahead, + behind), and the lap line shows how
## far you are up or down on your best lap at the same point of the circuit.

func _init() -> void:
	timeout_s = 300.0

func test_standings_show_gaps_and_the_lap_line_a_delta() -> void:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var t := s.arena as RaceTrack
	var rival := CombatHarness.kart(s, t.get_spawn_points()[0], t.spawn_heading(0), "Rival")
	var me := s.host_add_kart(1, "Me", t.get_spawn_points()[1], t.spawn_heading(1))
	CombatHarness.script_local_input(s)
	var track_id := str(t.track_def.id)
	var slow := PackedFloat32Array()
	for i in 400:
		slow.append(i * 2.0)  # a "best lap" at 5 m/s: we're well up on it
	var before: Dictionary = (Prefs.get_value("profile", "best_splits") as Dictionary).duplicate()
	var all := before.duplicate()
	all[track_id] = slow
	Prefs.set_value("profile", "best_splits", all)
	var hud := s.create_presentation(false)
	var race := s.mode as RaceMode
	while not race.go:
		await physics_frames(1)
	s.host_set_frame(rival, InputFrame.make(1.0))
	s.host_set_frame(me, InputFrame.make(1.0))
	await physics_frames(240)
	var lines := hud._scores.text.split("\n")
	assert_eq(lines.size(), 2, hud._scores.text)
	var rival_line := lines[0] if lines[0].contains("Rival") else lines[1]
	assert_true(rival_line.contains("  -") or rival_line.contains("  +"), "the rival's gap to you (%s)" % rival_line)
	assert_true(hud.race_panel.lap_label.text.contains(" -"), "up on the best lap (%s)" % hud.race_panel.lap_label.text)
	Prefs.set_value("profile", "best_splits", before)
	s.queue_free()

func test_a_new_best_lap_keeps_its_splits() -> void:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var t := s.arena as RaceTrack
	var me := s.host_add_kart(1, "Me", t.get_spawn_points()[0], t.spawn_heading(0))
	CombatHarness.script_local_input(s)
	var hud := s.create_presentation(false)
	var track_id := str(t.track_def.id)
	var before_best: Dictionary = (Prefs.get_value("profile", "best_laps") as Dictionary).duplicate()
	var before_splits: Dictionary = (Prefs.get_value("profile", "best_splits") as Dictionary).duplicate()
	var cleared := before_best.duplicate()
	cleared.erase(track_id)
	Prefs.set_value("profile", "best_laps", cleared)
	var timing := hud.race_panel.timing
	var fake := PackedFloat32Array([0.0, 1.0, 2.0, 3.0])
	timing.splits[me] = fake  # the lap that just ended, as the timing saw it
	s.emit_event("race_lap", [me, 1, 42.0])
	var saved: Variant = (Prefs.get_value("profile", "best_splits") as Dictionary).get(track_id)
	assert_true(saved != null and Array(saved) == Array(fake), "the best lap's splits are kept (%s)" % str(saved))
	Prefs.set_value("profile", "best_laps", before_best)
	Prefs.set_value("profile", "best_splits", before_splits)
	s.queue_free()
