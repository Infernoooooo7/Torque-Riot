extends TestCase
## REDLINE-SHOW-START / -FINISH: the fly-by fits before the lights and can be skipped; the finish bends
## time only offline and always puts it back.

func _session(extra: Dictionary = {}) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	var settings := {"mode": Redline.MODE, "track": "proving_ground", "bots": 3, "seed": 7, "map": "harbor", "race_laps": 1}
	settings.merge(extra, true)
	s.setup(true, settings, {1: {"name": "Tester"}})
	return s

## Headless matches have no camera: give this one a real one, as MatchSession does on a phone.
func _with_camera(s: MatchSession) -> RedlineFx:
	var cam := RedlineCamera.new()
	s.add_child(cam)
	cam.follow(s.karts[0])
	s._camera = cam
	s.create_presentation(false)
	return s.redline_fx

func after_each() -> void:
	Engine.time_scale = 1.0

func test_nobody_watching_no_wait() -> void:
	var s := _session()
	var before := (s.mode as RaceMode).countdown_left
	s.create_presentation(false)
	assert_eq((s.mode as RaceMode).countdown_left, before, "headless hosts start as before")
	s.queue_free()

func test_fly_by_comes_before_the_lights() -> void:
	var s := _session()
	var race := s.mode as RaceMode
	var before := race.countdown_left
	var fx := _with_camera(s)
	assert_near(race.countdown_left, before + fx.TUNING.intro_s, 0.001, "the host waits for it")
	assert_true(fx.intro.running and fx.intro.cam.current)
	await physics_frames(30)
	assert_true(fx.intro.plates.size() == 4 and (fx.intro.plates[1] as Label3D).text == str(s.names[1]), "name plates")
	s.set_physics_process(false)
	s.on_event("race_count", [3])
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(fx.intro.running, "the lights end it")
	assert_true(fx.camera.lens().current, "back behind the car")
	s.queue_free()

func test_any_press_skips_to_the_lights() -> void:
	var s := _session()
	var race := s.mode as RaceMode
	var fx := _with_camera(s)
	await physics_frames(30)
	var e := InputEventScreenTouch.new()
	e.pressed = true
	fx.intro._input(e)
	assert_false(fx.intro.running)
	assert_lt(race.countdown_left, fx.TUNING.lights_s + 0.01, "3, 2, 1 at once")
	assert_false((s.hud as RedlineHud).intro_hidden, "HUD back")
	s.queue_free()

func test_finish_slows_time_and_gives_it_back() -> void:
	var s := _session()
	var fx := _with_camera(s)
	fx.intro.stop()
	s.on_event("race_go", [])
	s.on_event("race_finish", [0, 1, 60.0])
	assert_near(Engine.time_scale, fx.TUNING.slowmo_scale, 0.001, "a beat of slow motion")
	assert_true(fx.finish.orbiting and fx.finish.cam.current, "round the car")
	assert_gt(fx.paper.emitted, 20, "confetti")
	s.set_physics_process(false)
	for i in 400:
		fx.finish._process(Engine.time_scale / 60.0)
	assert_eq(Engine.time_scale, 1.0, "time runs again")
	assert_eq(fx.camera.view, "tv", "then the trackside cameras")
	s.queue_free()

func test_leaving_mid_slowmo_resets_time() -> void:
	var s := _session()
	var fx := _with_camera(s)
	s.on_event("race_go", [])
	s.on_event("race_finish", [0, 2, 60.0])
	assert_lt(Engine.time_scale, 1.0)
	s.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(Engine.time_scale, 1.0)

func test_reduced_motion_has_no_slow_motion() -> void:
	Prefs.set_value("access", "reduced_motion", true, false)
	var s := _session()
	_with_camera(s)
	s.on_event("race_go", [])
	s.on_event("race_finish", [0, 1, 60.0])
	assert_eq(Engine.time_scale, 1.0)
	Prefs.set_value("access", "reduced_motion", false, false)
	s.queue_free()
