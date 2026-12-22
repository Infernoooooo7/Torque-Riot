extends TestCase
## REDLINE-RIVALS-RACE: a full field races every circuit on its own, cleanly, on input alone.

func _init() -> void:
	timeout_s = 120.0

func _circuits() -> Array[String]:
	var out: Array[String] = []
	for d in Redline.tracks():
		if not d.points3.is_empty():
			out.append(str(d.id))
	return out

func _run(settings: Dictionary) -> RedlinePace:
	var p := RedlinePace.new()
	add_child(p)
	p.start(settings)
	while not p.finished():
		await physics_frames(1)
	return p

func test_eight_cars_race_every_circuit_cleanly() -> void:
	var passes := 0
	for id in _circuits():
		var p: RedlinePace = await _run({"track": id, "race_laps": 1, "bot_difficulty": "hard", "redline_field": [{"car": "kitsura_r"}]})
		print("  %s: mean lap %.1f s, %d overtakes, %d car hits, %d wall hits (%d hard), %.1f s on walls" % [id, p.mean_lap(), p.overtakes,
			p.car_hits, int(p.total(p.wall_hits)), p.hard_hits, p.total(p.scrape)])
		assert_eq(p.mode.finish_order.size(), 8, "%s: everybody gets home" % id)
		assert_eq(p.resets, [], "%s: nobody has to be set back" % id)
		assert_lt(p.total(p.scrape), 4.0, "%s: no riding the walls (s, all eight together)" % id)
		assert_lt(p.hard_hits, 5.0, "%s: hard wall hits" % id)
		assert_lt(p.car_hits, 25.0, "%s: no pile-ups" % id)
		var path := p.mode.track().path
		assert_gt(path.length / p.mean_lap(), 45.0, "%s: at racing pace (m/s, standing start)" % id)
		passes += p.overtakes
		p.queue_free()
		await physics_frames(2)
	assert_gt(passes, 5, "they overtake")
