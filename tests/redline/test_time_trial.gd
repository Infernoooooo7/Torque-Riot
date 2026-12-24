extends TestCase
## TRIAL-2100: REDLINE's Time Trial: three laps alone against the ghost of your best one, driven by InputFrames.

const LOOK := {"car": "falcata_v10", "paint": "aa2211", "levels": {}}
const TRACK := "costa_alta"
const DIR := "user://test_ghosts_redline"

func _init() -> void:
	timeout_s = 170.0

func before_each() -> void:
	RedlineCareerHarness.fresh()
	RedlineGhostLap.dir = DIR
	RedlineGhostLap.forget(TRACK)

func after_each() -> void:
	RedlineGhostLap.forget(TRACK)
	RedlineGhostLap.dir = RedlineGhostLap.DIR
	RedlineCareerHarness.restore()

func _start(difficulty: String = "hard") -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	var settings := RedlineArcade.race("time_trial", TRACK, 0, "normal", "clear", LOOK, 5)
	settings["mode"] = Redline.MODE
	s.setup(true, settings, {1: {"name": "Me", "look": {RedlineCars.LOOK_KEY: LOOK}}})
	var brain := RedlineDriver.new(s.arena.get_waypoints())
	brain.setup_race(s, s.local_kart_id, 11)
	brain.apply_difficulty(BotDifficulty.get_def(difficulty))
	s.input_source = func(tick: int) -> InputFrame: return brain.think(s.karts[s.local_kart_id], tick)
	return s

func _until(done: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if done.call():
			return true
		await physics_frames(1)
	return done.call()

func _lap(car: String, time: float) -> RedlineGhostLap:
	var g := RedlineGhostLap.new()
	g.car = car
	g.time = time
	for i in 11:
		g.add(time * i / 10.0, Transform3D(Basis(Vector3.UP, 0.1 * i), Vector3(i * 10.0, i, 0)), i * 10.0)
	return g

func test_a_ghost_knows_where_it_was_and_when() -> void:
	var g := _lap("falcata_v10", 20.0)
	assert_near(g.pose(5.0).origin.x, 25.0, 0.01, "between two samples")
	assert_near(g.pose(5.0).basis.get_euler().y, 0.25, 0.01)
	assert_near(g.pose(99.0).origin.x, 100.0, 0.01, "holds the end")
	assert_near(g.time_at(55.0), 11.0, 0.01, "when it passed 55 m")

func test_a_ghost_survives_the_disk_and_rubbish_does_not() -> void:
	_lap("falcata_v10", 20.0).save(TRACK)
	var back := RedlineGhostLap.read(TRACK)
	assert_eq(back.car, "falcata_v10")
	assert_near(back.pose(5.0).origin.x, 25.0, 0.01)
	for junk: Variant in [7, {}, {"time": 20.0, "car": "falcata_v10", "data": PackedFloat32Array([1, 2, 3])}, {"time": NAN, "car": "x", "data": PackedFloat32Array()}]:
		var f := FileAccess.open(RedlineGhostLap.path_for(TRACK), FileAccess.WRITE)
		f.store_var(junk)
		f.close()
		assert_true(RedlineGhostLap.read(TRACK) == null, "refuses %s" % str(junk))

func test_without_a_lap_a_pace_car_drives_the_bronze_time() -> void:
	var s := _start()
	var m := s.mode as RedlineTimeTrial
	await physics_frames(5)
	assert_true(m.solo())
	assert_eq(m.targets.size(), 3)
	assert_true(m.targets[0] > m.targets[1] and m.targets[1] > m.targets[2], "gold asks the most")
	assert_true(m.run.ghost.pace, "nobody has driven here yet")
	assert_near(m.run.ghost.time, m.targets[0], 0.01)
	var path := m.track().path
	for k in 20:  # on the road all the way round
		var p := m.run.ghost.pose(m.targets[0] * k / 20.0).origin
		assert_true(p.distance_to(path.positions[path.closest(p, -1)]) < 14.0, "%d of 20" % k)
	s.queue_free()

func test_three_laps_the_best_becomes_the_ghost_and_pays_a_medal() -> void:
	var s := _start()
	var m := s.mode as RedlineTimeTrial
	assert_true(await _until(func() -> bool: return bool(m.state(s.local_kart_id)["started"]) and m.race_time > 12.0, 30.0))
	assert_true(m.run.view.visible, "the ghost is on the road with you")
	assert_true(str(m.note(s.local_kart_id)[0]).is_valid_float(), "the gap to it: %s" % str(m.note(s.local_kart_id)[0]))
	assert_true(await _until(func() -> bool: return m.over, 420.0), "three laps and it is done")
	var best := float(m.state(s.local_kart_id)["best_lap"])
	assert_near(m.points_of(s.local_kart_id), best * 100.0, 1.0)
	var kept := RedlineGhostLap.read(TRACK)
	assert_true(kept != null, "the lap was kept")
	assert_near(kept.time, best, 0.02, "the best one")
	assert_eq(kept.car, "falcata_v10")
	var r := RedlineRaceFlow.pay(s)
	assert_eq(int(r["best"]), roundi(best * 100.0))
	assert_true(bool(r["new_best"]))
	assert_true(m.medal(best) >= 1, "a good driver gets a medal: %.2f of %s" % [best, m.targets])
	s.queue_free()

func test_fewer_seconds_are_better() -> void:
	var d := RedlineArcade.by_id("time_trial")
	var paid := func(points: int) -> Dictionary: return RedlineProfile.award({"arcade": d.id, "track": TRACK, "points": points, "place": 4, "finished": true, "prize": 100})
	assert_false(bool(paid.call(0)["new_best"]), "no lap, no best")
	assert_true(bool(paid.call(7000)["new_best"]))
	assert_false(bool(paid.call(7100)["new_best"]), "slower")
	assert_eq(RedlineProfile.arcade_best(d.id, TRACK), 7000)
	assert_true(bool(paid.call(6900)["new_best"]))
	assert_eq(RedlineProfile.arcade_best(d.id, TRACK), 6900)
	assert_eq(d.points_text(6900), RedlineHudModel.clock(69.0))

func test_alone_the_finish_card_counts_nobody() -> void:
	var s := _start()
	s.create_presentation(false)
	await physics_frames(3)
	var hud := s.hud as RedlineHud
	hud.model.finished = true
	hud.open_card()
	await get_tree().process_frame
	assert_eq(hud.card.total, 1)
	assert_true(hud.card.find_child("of", true, false) == null, RedlineCareerHarness.texts(hud.card))
	s.queue_free()
	await physics_frames(2)
