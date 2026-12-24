extends TestCase
## REPLAY-2130: a REDLINE race written down while it is driven, and watched again from the results.

const LOOK := {"car": "falcata_v10", "paint": "aa2211", "levels": {}}

var _where: Array = []  ## [tick of the recording, kart_id, place, yaw] as it really was

func _init() -> void:
	timeout_s = 170.0

func before_each() -> void:
	RedlineCareerHarness.fresh()
	Prefs.set_value("profile", "howto_seen", 99)
	Prefs.set_value("profile", "practice_mode", Redline.MODE)
	_where.clear()

func after_each() -> void:
	Engine.time_scale = 1.0
	Redline.pending = {}
	RedlineCareerHarness.restore()
	Prefs.set_value("profile", "howto_seen", 0)
	Prefs.set_value("profile", "practice_mode", "scrap_brawl")

func _until(done: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if done.call():
			return true
		await physics_frames(1)
	return done.call()

## A short race against rivals, driven through InputFrames; over after `seconds` of racing.
func _raced(seconds: float, settings: Dictionary) -> Node:
	Redline.pending = settings
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await physics_frames(2)
	var s: MatchSession = d.get("session")
	var brain := RedlineDriver.new(s.arena.get_waypoints())
	brain.setup_race(s, s.local_kart_id, 11)
	brain.apply_difficulty(BotDifficulty.get_def("hard"))
	s.input_source = func(tick: int) -> InputFrame: return brain.think(s.karts[s.local_kart_id], tick)
	var m := s.mode as RaceMode
	assert_true(await _until(func() -> bool: return m.go, 20.0), "lights out")
	for i in int(seconds * 60.0):
		await physics_frames(1)
		if i % 60 == 30:
			for id: int in s.karts:
				_where.append([s.hud.get("replay").length(), id, (s.karts[id] as Kart).get_kart_position(), (s.karts[id] as Kart).heading])
	return d

func _over(s: MatchSession) -> RedlineRewardsScreen:
	var order: Array = s.karts.keys()
	for i in order.size():
		s.emit_event("race_finish", [order[i], i + 1, 60.0 + i])
	s.mode.host_end()
	await physics_frames(2)
	if s.hud.results == null:
		(s.hud.get("card") as RedlineFinishCard).closed.emit()
		await get_tree().process_frame
	return s.hud.results as RedlineRewardsScreen

func test_a_race_is_shown_as_it_was_driven() -> void:
	var d := await _raced(9.0, RedlineCareer.event_race(RedlineCareer.DEF.events[0], RedlineProfile.player_look(), 11))
	var s: MatchSession = d.get("session")
	var screen := await _over(s)
	var earned := RedlineProfile.credits
	assert_true(RedlineCareerHarness.press(screen, "Replay"), "offered with the results")
	var r: RedlineReplay = s.hud.get("replay")
	assert_true(r.playing)
	assert_false(s.hud.visible, "nothing of the race's own display over it")
	assert_gt(r.length(), 8.0)
	await physics_frames(4)
	assert_true(r.time < 0.1, "from the lights: %.2f" % r.time)
	for id: int in s.karts:  # not one tick anywhere but on the grid
		assert_true((s.karts[id] as Kart).visual.global_position.distance_to((s.karts[id] as Kart).get_kart_position()) < 1.0, "car %d" % id)
	for w: Array in _where:
		r.seek(w[0])
		await physics_frames(1)
		var car: Kart = s.karts[w[1]]
		# the recording runs on by the tick just played
		assert_true(car.get_kart_position().distance_to(w[2]) < 3.5, "%.2f s, car %d: %.2f m off" % [w[0], w[1], car.get_kart_position().distance_to(w[2])])
		assert_true(absf(angle_difference(car.heading, w[3])) < 0.12, "%.2f s, car %d faces %.2f" % [w[0], w[1], angle_difference(car.heading, w[3])])
	r.seek(3.0)
	var was: Vector3 = (s.karts[s.local_kart_id] as Kart).get_kart_position()
	await physics_frames(60)
	assert_near(r.time, 4.0, 0.06, "a second a second")
	assert_gt((s.karts[s.local_kart_id] as Kart).get_kart_position().distance_to(was), 5.0, "and it moves")
	r.set_paused(true)
	await physics_frames(20)
	var held := r.time
	await physics_frames(20)
	assert_eq(r.time, held, "paused")
	r.stop()
	await physics_frames(3)
	assert_true(s.hud.visible and s.hud.results == screen, "back at the results")
	assert_eq(Engine.time_scale, 1.0)
	assert_eq(RedlineProfile.credits, earned, "watching pays nothing")
	for id: int in s.karts:
		assert_false((s.karts[id] as Kart).remote, "the cars are the race's again")
	d.queue_free()
	await physics_frames(2)

func test_the_controls_fit_and_work() -> void:
	var d := await _raced(3.0, RedlineCareer.event_race(RedlineCareer.DEF.events[0], RedlineProfile.player_look(), 11))
	var s: MatchSession = d.get("session")
	var screen := await _over(s)
	var room := get_viewport().get_visible_rect()
	for c: Control in UiKit.focusables(screen):
		assert_true(room.encloses(c.get_global_rect()), "results: %s fits: %s" % [c.name, c.get_global_rect()])
	RedlineCareerHarness.press(screen, "Replay")
	await get_tree().create_timer(0.4).timeout
	var r: RedlineReplay = s.hud.get("replay")
	var v := r.view
	for c: Control in UiKit.focusables(v):
		assert_true(room.encloses(c.get_global_rect()), "%s on the screen: %s" % [c.name, c.get_global_rect()])
		assert_true(c.size.y >= 47.5, "%s is large enough: %s" % [c.name, c.size])
	var bar := (v.find_child("Controls", true, false) as Control).get_global_rect()
	assert_gt(bar.size.x, room.size.x * 0.85, "the bar runs along the screen: %s" % bar)
	assert_gt(bar.position.y, room.size.y * 0.6, "at its foot, not over the cars")
	assert_true(RedlineCareerHarness.press(v, "Play"))
	assert_true(r.paused)
	assert_true(RedlineCareerHarness.press(v, "Play"))
	assert_false(r.paused)
	assert_true(RedlineCareerHarness.press(v, "Slow"))
	assert_true(Engine.time_scale < 0.6, "slow motion")
	assert_true(RedlineCareerHarness.press(v, "Slow"))
	assert_eq(Engine.time_scale, 1.0)
	var first := r.watched
	assert_true(RedlineCareerHarness.press(v, "NextCar"))
	assert_ne(r.watched, first, "another car")
	var cam := r.camera_view
	assert_true(RedlineCareerHarness.press(v, "Camera"))
	assert_ne(r.camera_view, cam)
	(v.find_child("Time", true, false) as HSlider).value = 1.0
	await physics_frames(1)
	assert_near(r.time, 1.0, 0.1, "dragging the bar goes there")
	r.seek(r.length())
	await physics_frames(3)
	assert_true(r.paused, "stands at the end")
	RedlineCareerHarness.press(v, "Play")
	await physics_frames(2)
	assert_true(r.time < 0.5, "and starts over")
	v.go_back()
	await physics_frames(2)
	assert_false(r.playing, "Back leaves it")
	assert_true(s.hud.visible)
	d.queue_free()
	await physics_frames(2)

func test_wrecks_traffic_and_respawns_are_in_it() -> void:
	var settings := RedlineArcade.race("wreck_run", "costa_alta", 3, "normal", "clear", LOOK, 5)
	var d := await _raced(4.0, settings)
	var s: MatchSession = d.get("session")
	var r: RedlineReplay = s.hud.get("replay")
	var id: int = s.karts.keys()[-1]
	var at := r.length()
	s.emit_event("car_wreck", [id, s.local_kart_id, 1])
	await physics_frames(60)
	var screen := await _over(s)
	assert_true(RedlineCareerHarness.press(screen, "Replay"))
	r.seek(at - 0.5)
	await physics_frames(2)
	assert_false((s.karts[id] as RedlineCar).is_wrecked(), "not yet")
	await physics_frames(45)
	assert_true((s.karts[id] as RedlineCar).is_wrecked(), "now it is")
	r.seek(at - 1.0)
	await physics_frames(2)
	assert_false((s.karts[id] as RedlineCar).is_wrecked(), "and back again it isn't")
	d.queue_free()  # leaving in the middle of it
	await physics_frames(3)
	assert_eq(Engine.time_scale, 1.0)

func test_tricks_and_nitro_are_shown_once_and_count_for_nothing() -> void:
	var d := await _raced(4.0, RedlineArcade.race("stunt_run", "costa_alta", 2, "normal", "clear", LOOK, 5))
	var s: MatchSession = d.get("session")
	var r: RedlineReplay = s.hud.get("replay")
	var id: int = s.karts.keys()[-1]
	var at := r.length()
	s.emit_event("car_stunt", [id, 1, 1, 1, 1.0])
	s.emit_event("car_nitro", [id, RedlineCar.SURGE])
	s.emit_event("car_wreck", [s.karts.keys()[1], s.local_kart_id, 1])
	await physics_frames(90)
	var screen := await _over(s)
	var standings := str(s.mode.standings())
	assert_true(RedlineCareerHarness.press(screen, "Replay"))
	var told: Array = []
	s.event_applied.connect(func(kind: String, _a: Array) -> void: told.append(kind))
	var tricks: Array = []
	(s.karts[id] as RedlineCar).stunt_started.connect(func(_k: int, _dir: int, _turns: int, _secs: float) -> void: tricks.append(1))
	await physics_frames(5)
	r.seek(at - 0.2)
	await physics_frames(80)
	assert_eq(tricks.size(), 1, "the trick, once")
	assert_eq(told, [], "the race hears nothing of it")
	assert_eq(str(s.mode.standings()), standings, "and the points stay")
	d.queue_free()
	await physics_frames(3)

func test_none_in_free_ride() -> void:
	var d := await _raced(1.0, RedlineArcade.race("free_ride", "costa_alta", 0, "normal", "clear", LOOK, 5))
	assert_true((d.get("session") as MatchSession).hud.get("replay").length() == 0.0, "nothing is written down")
	d.queue_free()
	await physics_frames(3)
