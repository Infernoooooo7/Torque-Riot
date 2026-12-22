extends TestCase
## REDLINE-SHOW-COST: the whole show's script time with 8 cars at speed, all smoking and on nitro.

const FRAMES := 240
const BUDGET_MS := 3.0  ## per frame on the test machine, all parts together

func _time(fn: Callable) -> float:
	var t0 := Time.get_ticks_usec()
	for i in FRAMES:
		fn.call()
	return (Time.get_ticks_usec() - t0) / 1000.0 / FRAMES

func test_script_time_and_memory() -> void:
	timeout_s = 50.0
	MatchSession.force_audio = true
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": "proving_ground", "bots": 7, "seed": 7, "map": "harbor"}, {1: {"name": "T"}})
	s.create_presentation(true)
	RedlineSoundBank.finish_all()
	await physics_frames(5)
	s.set_physics_process(false)
	s.on_event("race_go", [])
	var fx := s.redline_fx
	var engines: Array[RedlineEngineSound] = []
	for id: int in s.karts:
		var k := s.karts[id] as RedlineCar
		k.set_physics_process(false)
		k.ball.freeze = true
		k.remote = true
		k._remote_velocity = k.forward_dir() * 70.0 + k.body_basis().x * 20.0
		k.nitro_active = true
		k.drift_dir = 1
		engines.append(k.visual.get_node("Engine") as RedlineEngineSound)
	var d := 1.0 / 60.0
	for i in 30:
		fx._process(d)
		s.hud._process(d)
	var nodes := Performance.get_monitor(Performance.OBJECT_COUNT)
	var parts := {
		"fx": _time(func() -> void: fx._process(d)),
		"fx tick": _time(func() -> void: fx._physics_process(d)),
		"hud": _time(func() -> void: s.hud._process(d)),
		"engines": _time(func() -> void:
			for e in engines:
				e._process(d)),
		"sound": _time(func() -> void: fx.sound._process(d))}
	var total := 0.0
	for p: String in parts:
		total += parts[p]
		print("show cost: %s %.3f ms" % [p, parts[p]])
	print("show cost: total %.2f ms per frame, 8 cars" % total)
	assert_lt(total, BUDGET_MS)
	assert_lt(Performance.get_monitor(Performance.OBJECT_COUNT) - nodes, 60.0, "nothing piles up over %d frames" % FRAMES)
	MatchSession.force_audio = false
	s.queue_free()
