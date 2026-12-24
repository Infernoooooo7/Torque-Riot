extends TestCase
## REDLINE-ARCADE (2.0.5): Knockout, Speed Trap, Drift Attack and Beat the Clock, driven by InputFrames;
## the ordinary race doesn't know they exist.

const LOOK := {"car": "falcata_v10", "paint": "aa2211", "levels": {}}

func _init() -> void:
	timeout_s = 110.0

func before_each() -> void:
	RedlineCareerHarness.fresh()

func after_each() -> void:
	RedlineCareerHarness.restore()

func _start(id: String, rivals: int = 5, extra: Dictionary = {}) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	var settings := RedlineArcade.race(id, "costa_alta", rivals, "normal", "clear", LOOK, 5)
	settings["mode"] = Redline.MODE
	settings.merge(extra, true)
	s.setup(true, settings, {1: {"name": "Me", "look": {RedlineCars.LOOK_KEY: LOOK}}})
	CombatHarness.script_local_input(s)
	return s

func _mode(s: MatchSession) -> RedlineArcadeMode:
	return s.mode as RedlineArcadeMode

## Somebody good at the wheel, by InputFrames like everybody else.
func _drive(s: MatchSession) -> void:
	var brain := RedlineDriver.new(s.arena.get_waypoints())
	brain.setup_race(s, s.local_kart_id, 11)
	brain.apply_difficulty(BotDifficulty.get_def("hard"))
	s.input_source = func(tick: int) -> InputFrame: return brain.think(s.karts[s.local_kart_id], tick)

func _until(s: MatchSession, done: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if done.call():
			return true
		await physics_frames(1)
	return done.call()

func test_the_ordinary_race_is_untouched() -> void:
	var quick := RedlineCareer.quick_race("costa_alta", 2, 3, "normal", "clear", LOOK, 5)
	assert_false(quick.has(RedlineArcade.KEY))
	assert_eq(Redline.make_mode(quick).get_script(), RedlineMode)
	assert_eq(Redline.make_mode({RedlineArcade.KEY: "nonsense"}).get_script(), RedlineMode, "an unknown kind is a race")
	assert_eq(RedlineArcade.all().size(), 9)
	for d in RedlineArcade.all():
		var m := Redline.make_mode(RedlineArcade.race(d.id, "neon_bay", 3, "normal", "clear", LOOK, 1))
		assert_true(m is RedlineArcadeMode, d.id)
		m.free()

func test_knockout_takes_the_last_car_each_time() -> void:
	var s := _start("knockout", 3, {"bot_difficulty": "easy"})  # it ends when the last person is out: this one stays in
	_drive(s)
	var m := _mode(s)
	var outs := CombatHarness.count_events(s, "race_finish")
	assert_true(await _until(s, func() -> bool: return m.go, 10.0))
	assert_near(m.clock_left(), m.rules.first_out_s, 0.1)
	var last := -1
	var seen := 0
	while not m.over and m.race_time < 120.0:
		last = m._compute_order()[m.alive().size() - 1]
		await physics_frames(1)
		if outs.size() > seen and m.alive().size() > 1:
			seen = outs.size()
			assert_eq(int(outs[-1][0]), last, "the last car on the road")
			assert_eq(int(outs[-1][1]), 5 - seen, "its place")
			assert_true(m.input_locked(last), "no more driving")
			assert_true((s.karts[last] as RedlineCar).ghost, "in nobody's way")
	assert_true(m.over, "it ends")
	assert_eq(outs.size(), 4, "three out and a winner")
	assert_near(float(outs[1][2]) - float(outs[0][2]), m.rules.out_every_s, 0.1)
	var places: Array = range(4).map(func(i: int) -> int: return m.result_for(m.standings()[i][0])["place"])
	assert_eq(places, [1, 2, 3, 4])
	assert_eq(m.standings()[0][0], outs[-1][0], "the one left wins")
	assert_eq(m.standings()[3][0], outs[0][0])
	assert_true((s.karts[outs[0][0]] as Kart).disabled, "gone from the road")
	s.queue_free()

func test_a_sleeper_is_the_first_out() -> void:
	var s := _start("knockout", 3)
	var m := _mode(s)
	var me := s.local_kart_id
	assert_true(await _until(s, func() -> bool: return bool(m.state(me)["finished"]), 60.0))
	assert_near(m.race_time, m.rules.first_out_s, 0.1)
	assert_eq(m.finish_place(me), 4)
	assert_true(await _until(s, func() -> bool: return m.over, 10.0), "nobody left to watch: it ends")
	assert_eq(m.result_for(me)["place"], 4)
	assert_true(m.result_for(me)["finished"])
	s.queue_free()

func test_speed_trap_adds_up_the_speeds() -> void:
	var s := _start("speed_trap", 3)
	_drive(s)
	var m := _mode(s)
	var me := s.local_kart_id
	var hits := CombatHarness.count_events(s, "arcade_points")
	var flags: Array = []
	s.event_applied.connect(func(kind: String, a: Array) -> void:
		if kind == "race_finish":
			flags.append([a[0], a[1], a[2], m._compute_order().find(int(a[0])) + 1]))
	var top := 0.0
	var seen := 0
	var sum := 0.0
	while not m.over and m.race_time < 300.0:
		await physics_frames(1)
		var v := (s.karts[me] as RedlineCar).get_velocity().length() * 3.6
		while seen < hits.size():
			if int(hits[seen][0]) == me and not m.over:
				assert_near(float(hits[seen][2]), v, 12.0, "the speed it was doing")
				sum += float(hits[seen][2])
			seen += 1
		top = maxf(top, v)
	assert_true(m.over)
	var n := hits.filter(func(h: Array) -> bool: return int(h[0]) == me).size()
	assert_eq(n, m.rules.gates_per_lap * m.rules.laps, "every camera once a lap")
	assert_near(m.points_of(me), sum, 1.0)
	for f: Array in flags:
		assert_eq(int(f[1]), int(f[3]), "the flag tells the place by points at that moment")
	assert_near(float(m.result_for(me)["points"]), sum, 1.0)
	var rows := m.standings()
	for i in rows.size() - 1:
		assert_true(m.points_of(rows[i][0]) >= m.points_of(rows[i + 1][0]), "most km/h first")
	print("  speed trap: ", m.race_rows())
	s.queue_free()

func test_a_trap_counts_once() -> void:
	var s := _start("speed_trap", 0)
	var m := _mode(s)
	var me := s.local_kart_id
	await _until(s, func() -> bool: return m.go, 10.0)
	var t := s.arena as RaceTrack
	var car := s.karts[me] as RedlineCar
	var hits := CombatHarness.count_events(s, "arcade_points")
	for k in 3:  # set down before the first camera again and again
		var at := m.gates[0] - 12.0
		car.respawn_at(t.path.pos_at(at), t.path.heading_at(at))
		s.host_set_frame(me, InputFrame.make(1.0))
		await physics_frames(200)
	assert_eq(hits.filter(func(h: Array) -> bool: return int(h[0]) == me).size(), 1)
	s.queue_free()

func test_drifting_scores_and_the_wall_takes_it() -> void:
	var s := _start("drift_attack", 0)
	var m := _mode(s)
	var me := s.local_kart_id
	await _until(s, func() -> bool: return m.go, 10.0)
	await CombatHarness.frames(self, s, me, InputFrame.make(1.0), 60)
	assert_near(m.points_of(me), 0.0, 0.01, "driving straight earns nothing")
	m.host_drift(me, 40.0, 0.4, 1.0)
	assert_gt(m.run_of(me)[0], 0.0, "a run is building")
	var alone := float(m.run_of(me)[0]) * int(m.run_of(me)[1])
	m.host_drift(me, 40.0, 0.4, 2.5)
	assert_gt(int(m.run_of(me)[1]), 1, "a long one multiplies")
	assert_gt(float(m.run_of(me)[0]) * int(m.run_of(me)[1]), alone * 3.0)
	(s.karts[me] as RedlineCar).wall_hit.emit(9.0)
	assert_eq(float(m.run_of(me)[0]), 0.0, "lost at the wall")
	m.host_drift(me, 40.0, 0.4, 1.0)
	await CombatHarness.frames(self, s, me, InputFrame.make(1.0), int(m.rules.chain_s * 60.0) + 20)
	assert_near(m.points_of(me), alone, 2.0, "and banked when it ends well")
	s.queue_free()

func test_drift_attack_runs_out_of_time() -> void:
	var s := _start("drift_attack", 5)
	_drive(s)
	var m := _mode(s)
	assert_true(await _until(s, func() -> bool: return m.over, 180.0))
	assert_near(float(m.result_for(s.local_kart_id)["time"]), m.rules.time_s, 0.1)
	var rows := m.race_rows()
	print("  drift attack: ", rows)
	assert_gt(m.points_of(m.standings()[0][0]), 0.0, "somebody drifted")
	assert_gt(m.points_of(m.standings()[2][0]), 0.0, "rivals drift too")
	s.queue_free()

func test_stunt_run_pays_for_tricks_and_chains_them() -> void:
	var s := _start("stunt_run", 0, {"bots": 1})
	var m := _mode(s) as RedlineStuntRun
	var me := s.local_kart_id
	await _until(s, func() -> bool: return m.go, 10.0)
	await physics_frames(5)
	assert_near(m.clock_left(), m.rules.time_s, 0.3)
	var car := s.karts[me] as RedlineCar
	car.stunt_landed.emit(RedlineCar.STUNT_ROLL, 1)
	assert_near(m.points_of(me), 1000.0, 0.1)
	assert_eq(m.times_of(me), 2)
	car.stunt_landed.emit(RedlineCar.STUNT_SPIN, 2)
	assert_near(m.points_of(me), 1000.0 + 3600.0 * 2.0, 0.1, "a double, times two")
	car.wall_hit.emit(12.0)
	assert_eq(m.times_of(me), 1, "a crash ends the chain")
	assert_near(m.points_of(me), 8200.0, 0.1, "not the points")
	var t := s.arena as RedlineTrack
	assert_gt(RedlineRamps.spots(t, true).size(), RedlineRamps.spots(t).size(), "more ramps than a race")
	s.queue_free()

func test_rivals_fly_in_stunt_run() -> void:
	var s := _start("stunt_run", 4)
	_drive(s)
	var m := _mode(s)
	assert_true(await _until(s, func() -> bool: return m.over, 180.0))
	print("  stunt run: ", m.standings().map(func(r: Array) -> String: return "%s: %d" % [r[0], int(m.points_of(r[0]))]))
	var scored := m.standings().filter(func(r: Array) -> bool: return m.points_of(r[0]) > 0.0)
	assert_gt(scored.size(), 2, "most of them do tricks")
	s.queue_free()

func test_wreck_run_pays_for_wrecks_and_chains_them() -> void:
	var s := _start("wreck_run", 2)
	var m := _mode(s) as RedlineWreckRun
	var me := s.local_kart_id
	await _until(s, func() -> bool: return m.go, 10.0)
	await physics_frames(5)
	assert_near(m.clock_left(), m.rules.time_s, 0.3)
	var others := s.karts.keys().filter(func(id: int) -> bool: return id != me)
	var pay := m.rules.wreck_points
	m.host_wreck(me, others[0])
	assert_near(m.points_of(me), pay, 0.1)
	m.host_wreck(me, others[1])
	assert_near(m.points_of(me), pay * 3.0, 0.1, "the second in a row counts twice")
	assert_eq(m.times_of(me), 3)
	m.host_wreck(others[0], me)
	assert_eq(m.times_of(me), 1, "wrecked yourself: the chain is gone")
	assert_near(m.points_of(me), pay * 3.0, 0.1, "not the points")
	m.host_wreck(me, others[1])
	await physics_frames(int(m.rules.chain_s * 60.0) + 10)
	assert_eq(m.times_of(me), 1, "and it doesn't wait for ever")
	s.queue_free()

func test_a_tank_fills_by_itself_in_wreck_run() -> void:
	var s := _start("wreck_run", 1)
	var m := _mode(s)
	await _until(s, func() -> bool: return m.go, 10.0)
	var car := s.karts[s.local_kart_id] as RedlineCar
	car.nitro = 0.0
	await physics_frames(120)
	assert_gt(car.nitro, m.rules.tank_per_s * 1.8, "standing still, too")
	s.queue_free()

func test_rivals_hunt_in_wreck_run() -> void:
	var s := _start("wreck_run", 5)
	_drive(s)
	var m := _mode(s)
	var wrecks := CombatHarness.count_events(s, "car_wreck")
	var resets := CombatHarness.count_events(s, "car_reset")
	assert_true(await _until(s, func() -> bool: return m.over, 180.0))
	assert_near(float(m.result_for(s.local_kart_id)["time"]), m.rules.time_s, 0.1)
	var by_rivals := wrecks.filter(func(w: Array) -> bool: return int(w[1]) != s.local_kart_id)
	var strays := resets.filter(func(w: Array) -> bool: return str(w[1]) != RedlineMode.WRECKED)
	print("  wreck run: %d wrecks, %d by rivals, %d cars lost otherwise, %s" % [wrecks.size(), by_rivals.size(), strays.size(), m.race_rows()])
	assert_gt(by_rivals.size(), 5, "they are after each other, and you")
	assert_lt(strays.size(), 6, "without losing the road over it")
	s.queue_free()

func test_beat_the_clock_gives_time_at_gates() -> void:
	var s := _start("beat_the_clock", 0)
	_drive(s)
	var m := _mode(s)
	var me := s.local_kart_id
	await _until(s, func() -> bool: return m.go, 10.0)
	assert_eq(s.karts.size(), 1, "you against the clock")
	assert_near(m.clock_left(), m.rules.start_s, 0.1)
	var hits := CombatHarness.count_events(s, "arcade_points")
	var before := m.clock_left()
	while hits.is_empty() and m.race_time < 60.0:
		before = m.clock_left()
		await physics_frames(1)
	assert_gt(m.clock_left(), before + 1.0, "a gate adds time")
	assert_true(await _until(s, func() -> bool: return m.over, 600.0), "but never enough for ever")
	var r := m.result_for(me)
	print("  beat the clock: %d gates in %.0f s, %s" % [r["points"], r["time"], r["place_label"]])
	assert_eq(int(r["points"]), hits.size())
	assert_true(int(r["points"]) >= m.rules.medals[1], "a good driver gets silver or better")
	s.queue_free()

func test_sleeping_on_the_clock() -> void:
	var s := _start("beat_the_clock", 0)
	var m := _mode(s)
	assert_true(await _until(s, func() -> bool: return m.over, 60.0))
	var r := m.result_for(s.local_kart_id)
	assert_eq(int(r["points"]), 0)
	assert_eq(str(r["place_label"]), "No medal")
	assert_near(float(r["time"]), m.rules.start_s, 0.1)
	s.queue_free()

func test_medals() -> void:
	var m := RedlineArcade.by_id("beat_the_clock")
	assert_eq([m.medal(0), m.medal(m.medals[0]), m.medal(m.medals[1]), m.medal(m.medals[2])], [0, 1, 2, 3])
	assert_true(m.medals[0] < m.medals[1] and m.medals[1] < m.medals[2])

func test_paid_once_and_the_best_is_kept() -> void:
	var s := _start("speed_trap", 2)
	RedlineRaceFlow.attach(s)
	var m := _mode(s)
	await _until(s, func() -> bool: return m.go, 10.0)
	s.emit_event("arcade_points", [s.local_kart_id, 640.0, 210.0, 2])
	m.host_end()
	var before := RedlineProfile.credits
	var receipt := RedlineRaceFlow.pay(s)
	assert_eq(str(receipt["arcade"]), "speed_trap")
	assert_true(bool(receipt["new_best"]))
	assert_eq(int(receipt["best"]), 640)
	assert_gt(RedlineProfile.credits, before)
	assert_eq(RedlineProfile.arcade_best("speed_trap", "costa_alta"), 640)
	assert_eq(RedlineProfile.arcade_best("speed_trap", "neon_bay"), 0, "each track its own")
	RedlineRaceFlow.pay(s)
	RedlineCareerHarness.reopen()
	assert_eq(RedlineProfile.arcade_best("speed_trap", "costa_alta"), 640, "still there after a restart")
	s.queue_free()

func test_bad_saves_are_cleaned() -> void:
	var c := RedlineSave.clean({"arcade": {"speed_trap/costa_alta": 900, "speed_trap/nowhere": 5, "x": "y", "knockout/neon_bay": -4}})
	assert_eq(c["arcade"], {"speed_trap/costa_alta": 900})

func test_again_is_the_same_kind() -> void:
	var a := RedlineRaceFlow.again(RedlineArcade.race("knockout", "neon_bay", 4, "hard", "storm", LOOK, 9))
	assert_eq([a[RedlineArcade.KEY], a["track"], a["bots"], a["bot_difficulty"], a["weather"]], ["knockout", "neon_bay", 4, "hard", "storm"])
	assert_eq((a["redline_field"] as Array).size(), 4)

func test_the_display_says_what_matters() -> void:
	for want: Array in [["knockout", "CARS LEFT"], ["speed_trap", "LAP 1/"], ["drift_attack", "DRIFT ATTACK"], ["wreck_run", "WRECK RUN"], ["beat_the_clock", "NEXT GATE"]]:
		var s := _start(want[0], 0 if want[0] == "beat_the_clock" else 3)
		var h := s.create_presentation(false) as RedlineHud
		await _until(s, func() -> bool: return _mode(s).go, 10.0)
		await physics_frames(5)
		h._process(0.016)
		assert_true(h.lap_label.text.contains(want[1]), "%s: '%s'" % [want[0], h.lap_label.text])
		assert_false(h.lap_label.text.contains("99"), h.lap_label.text)
		if want[0] != "speed_trap":
			assert_eq(h.clock_label.text, RedlineHud._tenths(_mode(s).clock_left()), want[0])
		s.queue_free()
		await physics_frames(2)

func test_from_the_lights_to_the_rewards_and_again() -> void:
	Prefs.set_value("profile", "howto_seen", 99)
	Prefs.set_value("profile", "practice_mode", Redline.MODE)
	for id: String in ["beat_the_clock", "knockout"]:
		Redline.pending = RedlineArcade.race(id, "glacier_pass", 2, "easy", "clear", LOOK, 17)
		var d: Node = load("res://src/main/drive_test.tscn").instantiate()
		add_child(d)
		await physics_frames(2)
		var s: MatchSession = d.get("session")
		s.input_source = func(_t: int) -> InputFrame: return InputFrame.new()  # asleep: out as early as can be
		assert_true(await _until(s, func() -> bool: return s.mode.over, 60.0), id)
		var hud := s.hud as RedlineHud
		assert_true(await _until(s, func() -> bool: return hud.card != null or hud.results != null, 10.0), "the finish card")
		if hud.results == null:
			assert_true(RedlineCareerHarness.texts(hud.card).contains(RedlineArcade.by_id(id).title), "with the game's own line")
			hud.card.closed.emit()
			await get_tree().process_frame
		var screen := hud.results as RedlineRewardsScreen
		assert_true(screen != null, "the rewards")
		var says := RedlineCareerHarness.texts(screen)
		assert_true(says.contains(RedlineArcade.by_id(id).title), says)
		assert_true(says.contains("No medal" if id == "beat_the_clock" else "3rd"), says)
		(screen.find_child("Again", true, false) as Button).pressed.emit()
		assert_eq(Redline.pending[RedlineArcade.KEY], id, "the same game again")
		Redline.pending = {}
		d.queue_free()
		await physics_frames(3)
	Prefs.set_value("profile", "howto_seen", 0)
	Prefs.set_value("profile", "practice_mode", "scrap_brawl")
