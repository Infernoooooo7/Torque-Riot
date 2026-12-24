extends TestCase
## REDLINE-BLUE-260: Blue Lights. Everybody who isn't a person is a patrol car after you; the heat rises,
## more of them come, and slow with one beside you is caught.

const LOOK := {"car": "falcata_v10", "paint": "aa2211", "levels": {}}

func _init() -> void:
	timeout_s = 200.0

func before_each() -> void:
	RedlineCareerHarness.fresh()

func after_each() -> void:
	RedlineCareerHarness.restore()

func _start(units: int = 7, players: int = 1, extra: Dictionary = {}) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	var settings := RedlineArcade.race("blue_lights", "crown_city", units, "normal", "clear", LOOK, 5)
	settings["mode"] = Redline.MODE
	settings.merge(extra, true)
	var who := {}
	for i in players:
		who[1 if i == 0 else 100 + i] = {"name": "P%d" % i, "look": {RedlineCars.LOOK_KEY: LOOK}}
	s.setup(true, settings, who)
	CombatHarness.script_local_input(s)
	return s

func _mode(s: MatchSession) -> RedlineBlueLights:
	return s.mode as RedlineBlueLights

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

func _on_road(s: MatchSession) -> int:
	return _mode(s).units().filter(func(id: int) -> bool: return not (s.karts[id] as Kart).disabled).size()

func test_everybody_else_is_a_patrol_car() -> void:
	var s := _start(7)
	var m := _mode(s)
	var me := s.local_kart_id
	assert_eq(m.units().size(), 7)
	assert_eq(m.runners(), [me])
	assert_false(m.is_unit(me))
	for id: int in m.units():
		var car := s.karts[id] as RedlineCar
		assert_true(m.rules.police_cars.has(str(car.spec.id)), str(car.spec.id))
		assert_true((car.visual as RedlineCarVisual).police, "with lights on the roof")
		assert_true(str(s.names[id]).begins_with("Unit "), str(s.names[id]))
	assert_false(((s.karts[me] as RedlineCar).visual as RedlineCarVisual).police)
	assert_eq(_on_road(s), m.rules.units_at[0], "only a few at first")
	s.queue_free()

func test_standing_still_gets_you_caught() -> void:
	var s := _start(3)
	var m := _mode(s)
	assert_true(await _until(s, func() -> bool: return m.over, 40.0), "caught")
	assert_true(m.is_busted(s.local_kart_id))
	assert_lt(m.race_time, 25.0, "soon")
	assert_eq(m.finish_text(s.local_kart_id), "BUSTED")
	assert_eq(str(m.result_for(s.local_kart_id)["place_label"]), "No medal")
	s.queue_free()

func test_a_good_driver_gets_away_while_the_heat_rises() -> void:
	var s := _start(7)
	_drive(s)
	var m := _mode(s)
	var me := s.local_kart_id
	var hits := CombatHarness.count_events(s, "car_wreck")
	var sent := CombatHarness.count_events(s, "respawn")
	await _until(s, func() -> bool: return m.go, 10.0)
	var near_s := 0.0
	var most := 0
	while not m.over and m.race_time < 200.0:
		await physics_frames(6)
		most = maxi(most, _on_road(s))
		near_s += 0.1 if m.nearest_unit(me) < 60.0 else 0.0
	print("  blue lights: %.0f s, heat %d, %d units out, one within 60 m for %.0f s, %d wrecks, %d sent, %d points, busted %s" % [
		m.race_time, m.heat, most, near_s, hits.size(), sent.size(), m.points_of(me), m.is_busted(me)])
	assert_false(m.is_busted(me))
	assert_eq(m.heat, m.rules.units_at.size())
	assert_eq(most, 7)
	assert_gt(near_s, 50.0, "they stay with a quick car")
	assert_gt(m.points_of(me), 10000.0)
	assert_eq(m.finish_text(me), "YOU GOT AWAY")
	s.queue_free()

func test_the_meter_fills_beside_a_unit_and_drains_alone() -> void:
	var s := _start(3)
	var m := _mode(s)
	var me := s.local_kart_id
	await _until(s, func() -> bool: return m.danger(me) > 0.2, 30.0)
	assert_gt(m.danger(me), 0.2, "stopped with a unit there")
	for id: int in m.units():
		s.emit_event("unit_off", [id])
	var was := m.danger(me)
	await physics_frames(60)
	assert_lt(m.danger(me), was, "nobody near: it drains")
	s.queue_free()

func test_a_unit_left_behind_is_sent_again() -> void:
	var s := _start(3)
	_drive(s)
	var m := _mode(s)
	await _until(s, func() -> bool: return m.race_time > 4.0, 20.0)
	var id: int = m.units()[0]
	s.emit_event("unit_off", [id])
	assert_true((s.karts[id] as Kart).disabled)
	assert_true(await _until(s, func() -> bool: return not (s.karts[id] as Kart).disabled, 12.0), "it comes back")
	var k := m.traffic.slot(id)
	m.traffic.forget_tick()
	m.traffic.update(s, s.tick)
	var gap := absf(m.traffic.ahead(m.traffic.slot(s.local_kart_id), k))
	assert_gt(gap, 40.0, "not out of thin air beside you")
	assert_lt(gap, m.rules.lost_m + 10.0)
	s.queue_free()

func test_two_people_run_together() -> void:
	var s := _start(4, 2)
	var m := _mode(s)
	assert_eq(m.runners().size(), 2)
	assert_eq(m.units().size(), 4)
	assert_false(m.solo(), "then places count")
	await _until(s, func() -> bool: return m.go, 10.0)
	s.emit_event("arcade_points", [m.runners()[1], 500.0, 0.0, -1])
	assert_true(await _until(s, func() -> bool: return m.over, 60.0), "both asleep: both caught")
	assert_eq(m.race_rows().size(), 2, "patrol cars are not in the table")
	assert_eq(int(m.result_for(m.runners()[1])["place"]), 1)
	s.queue_free()

func test_the_display() -> void:
	var s := _start(5)
	var h := s.create_presentation(false) as RedlineHud
	var m := _mode(s)
	await _until(s, func() -> bool: return m.go, 10.0)
	await physics_frames(5)
	h._process(0.016)
	assert_eq(h.lap_label.text, "HEAT 1")
	assert_eq(h.clock_label.text, RedlineHud._tenths(m.clock_left()))
	assert_true(h.ahead_label.text.contains(" m"), "how near they are: '%s'" % h.ahead_label.text)
	assert_false(h.danger_bar.visible)
	await _until(s, func() -> bool: return m.danger(s.local_kart_id) > 0.3, 30.0)
	h._process(0.016)
	assert_true(h.danger_bar.visible)
	assert_near(h.danger_bar.value, m.danger(s.local_kart_id), 0.01)
	s.queue_free()
