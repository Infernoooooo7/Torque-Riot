extends TestCase
## 2.3: auto steer (Settings > Controls > REDLINE left thumb). The car follows the road and brakes for
## bends by itself; left and right pick a lane (or the ramp on that side), DRIFT and NITRO stay yours.

func _init() -> void:
	timeout_s = 100.0

func _race(track: String) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": track, "bots": 0, "seed": 3, "race_laps": 1, "weather": "clear"},
		{1: {"name": "Me", "look": {RedlineCars.LOOK_KEY: {"car": "falcata_v10"}}}})
	CombatHarness.script_local_input(s)
	while not (s.mode as RaceMode).go:
		await physics_frames(1)
	return s

func test_a_lap_without_touching_the_wheel() -> void:
	var s := await _race("glacier_pass")
	var me := s.local_kart_id
	var pilot := RedlineCopilot.new(s, me)
	var hits: Array[float] = []
	(s.karts[me] as RedlineCar).wall_hit.connect(func(v: float) -> void: hits.append(v))
	var ticks := 0
	while not bool((s.mode as RaceMode).state(me)["finished"]) and ticks < 60 * 110:
		ticks += 1
		var f := InputFrame.make(1.0)
		pilot.steer(f, 0.0)
		s.host_set_frame(me, f)
		await physics_frames(1)
	print("  one lap by itself: %.1f s, wall hits %s" % [ticks / 60.0, hits])
	assert_true(bool((s.mode as RaceMode).state(me)["finished"]), "all the way round")
	assert_lt(hits.filter(func(v: float) -> bool: return v > 6.0).size(), 2)
	s.queue_free()

func test_left_and_right_pick_the_lane_and_the_ramp() -> void:
	for id: String in ["neon_bay", "glacier_pass", "sakura_heights"]:
		var s := await _race(id)
		var me := s.local_kart_id
		var car := s.karts[me] as RedlineCar
		var track := s.arena as RedlineTrack
		var pilot := RedlineCopilot.new(s, me)
		var hard: Array[float] = []
		car.wall_hit.connect(func(v: float) -> void: hard.append(v))
		var spots := RedlineRamps.spots(track)
		var tried := {}
		var jumped := {}
		var air := 0.0
		for i in 60 * 70:  # a lap by auto steer, one push per ramp, as soon as it is 200 m away and the wheels are down
			if bool((s.mode as RaceMode).state(me)["finished"]):
				break
			var at := track.path.dist_of(track.path.closest(car.get_kart_position()))
			var push := 0.0
			for q in spots:
				var to := fposmod(float(q["from"]) - at, track.path.length)
				if to < 200.0 and to > 70.0 and car.grounded:
					push = signf(float(q["lane"]) - track.line_offset(track.path.index_at(float(q["from"]))))
					tried[q["from"]] = true
				elif to > track.path.length - 60.0 and car.air_time > 0.4:
					jumped[q["from"]] = true
			var f := InputFrame.make(1.0)
			pilot.steer(f, push)
			s.host_set_frame(me, f)
			await physics_frames(1)
			air = maxf(air, car.air_time)
		print("  %s: took %d of %d ramps by auto steer, %.2f s longest flight, wall hits %s" % [id, jumped.size(), tried.size(), air, hard])
		assert_gt(tried.size(), 0, id)
		assert_eq(jumped.size(), tried.size(), "%s: one push towards a ramp and it takes it" % id)
		assert_true(hard.is_empty() or hard.max() < 6.0, "%s: and lands on the road" % id)
		assert_eq(pilot.lane, 0, "%s: and goes back to the line" % id)
		s.queue_free()
		await physics_frames(2)

func test_the_thumbs_still_drift_and_do_tricks() -> void:
	var s := await _race("neon_bay")
	var me := s.local_kart_id
	var t := RedlineTouch.new()
	t.steer_style = "auto"
	add_child(t)
	t.steer_style = "auto"
	assert_true(t.arrows(), "the arrows are there")
	t.copilot = RedlineCopilot.new(s, me)
	t.racing = true
	var f := InputFrame.new()
	f.tick = 1
	t._button_touch[1] = "drift"
	t.merge_into(f)
	assert_true(f.drift)
	assert_gt(absf(f.steer), RedlineCar.HANDLING.drift_steer, "a slide starts whatever the road does")
	var car := s.karts[me] as RedlineCar
	t._button_touch.clear()
	t._button_touch[1] = "right"
	car.air_time = 0.5
	car.grounded = false
	f = InputFrame.new()
	t.merge_into(f)
	assert_eq(f.steer, 1.0, "in the air the arrows are yours: a barrel roll")
	t.queue_free()
	s.queue_free()
