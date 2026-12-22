extends TestCase
## REDLINE-RIVALS-PACE: bends taken at the speed the tyres allow, difficulty, upgrades, fairness, cost.

const TRACK := "glacier_pass"

func _init() -> void:
	timeout_s = 120.0

func _start(settings: Dictionary) -> RedlinePace:
	var p := RedlinePace.new()
	add_child(p)
	var all := {"track": TRACK, "race_laps": 1, "bots": 2, "redline_field": [{"car": "kitsura_r"}]}
	all.merge(settings, true)
	p.start(all)
	return p

func _lap(settings: Dictionary) -> float:
	var p := _start(settings)
	while not p.finished():
		await physics_frames(1)
	var t := p.mean_lap()
	p.queue_free()
	await physics_frames(2)
	return t

func test_harder_rivals_are_faster() -> void:
	var easy: float = await _lap({"bot_difficulty": "easy"})
	var normal: float = await _lap({"bot_difficulty": "normal"})
	var hard: float = await _lap({"bot_difficulty": "hard"})
	print("  %s, kitsura_r: easy %.1f s, normal %.1f s, hard %.1f s" % [TRACK, easy, normal, hard])
	assert_gt(easy / normal, 1.02, "easy is slower than normal")
	assert_gt(normal / hard, 1.02, "normal is slower than hard")
	assert_lt(easy / hard, 1.3, "but still a race")

func test_upgrades_make_rivals_faster() -> void:
	var levels := RedlineUpgrades.maxed()
	var stock: float = await _lap({"bot_difficulty": "hard", "redline_field": [{"car": "halden_gt"}]})
	var tuned: float = await _lap({"bot_difficulty": "hard", "redline_field": [{"car": "halden_gt", "levels": levels}]})
	print("  halden_gt: stock %.1f s, fully upgraded %.1f s" % [stock, tuned])
	assert_gt(stock / tuned, 1.05)

func test_bends_are_taken_within_the_grip() -> void:
	var p := _start({"bots": 1, "bot_difficulty": "hard"})
	var line := p.mode.traffic.line
	var car := p.session.karts[0] as RedlineCar
	var limit := line.speeds(car, 1.0)
	var worst := 0.0
	var braked := false
	var slid := 0.0
	while not p.finished():
		await physics_frames(1)
		if not p.mode.go or p.mode.traffic.ids.is_empty():
			continue
		var i := p.mode.traffic.idx[0]
		if not car.is_drifting():
			worst = maxf(worst, p.mode.traffic.speed[0] / limit[i])
		braked = braked or car.braking > 0.3
		slid = maxf(slid, absf(rad_to_deg(car.slip)))
	print("  fastest through a bend: %.2f of the limit; biggest slide %.0f deg" % [worst, slid])
	assert_lt(worst, 1.08, "never much over what the tyres and brakes can do")
	assert_gt(worst, 0.88, "and not asleep")
	assert_true(braked, "brakes for bends")
	assert_lt(slid, 75.0, "no spins")
	p.queue_free()

func test_give_and_take_is_small_and_off_on_hard() -> void:
	var d := RedlineDriver.DRIVING
	for i in d.ids.size():
		assert_lt(d.band_ahead[i], 0.1)
		assert_lt(d.corner[i] + d.band_behind[i] + d.skill_corner * 0.5, d.corner_max + 0.03, "%s: no pace beyond the driver's own" % d.ids[i])
	assert_eq(d.band_ahead[d.level("hard")] + d.band_behind[d.level("hard")], 0.0, "Hard: none")
	var p := _start({"bots": 3, "bot_difficulty": "easy", "players": {1: {"name": "Parked"}}})
	CombatHarness.script_local_input(p.session)
	while p.mode.race_time < 15.0:
		await physics_frames(1)
	for id: int in p.session._bots:
		var b := p.session._bots[id] as RedlineDriver
		var alone := d.corner[0] + (b.skill - 0.5) * d.skill_corner
		assert_near(b._pace, alone - d.band_ahead[0], 0.002, "far ahead of the player: a little slower, no more")
		assert_near((p.session.karts[id] as RedlineCar).speed_mult, 1.0, p.mode.def.draft_bonus + 0.001, "never through extra speed")
	p.queue_free()

func test_rivals_get_round_a_car_that_never_starts() -> void:
	var p := _start({"bots": 7, "bot_difficulty": "hard", "players": {1: {"name": "Asleep"}}})
	CombatHarness.script_local_input(p.session)
	var me := p.session.karts[p.session.local_kart_id] as RedlineCar
	var hits: Array = []
	me.car_hit.connect(func(_o: RedlineCar, v: float) -> void: hits.append(v))
	while p.mode.race_time < 12.0:
		await physics_frames(1)
	for id: int in p.session._bots:
		assert_gt(p.mode.progress(id), 60.0, "%s is past" % p.session.names[id])
	assert_lt(hits.max() if not hits.is_empty() else 0.0, 8.0, "without ramming the player (m/s)")
	p.queue_free()

func test_thinking_is_cheap() -> void:
	var p := _start({"bots": 8, "bot_difficulty": "hard"})
	while p.mode.race_time < 6.0:
		await physics_frames(1)
	var best := INF
	for round_i in 5:  # the calmest of a few seconds: other programs share this computer
		var sum := 0.0
		for i in 60:
			await physics_frames(1)
			sum += p.time_thinking()
		best = minf(best, sum / 60.0)
	print("  eight rivals think for %.3f ms per tick" % best)
	assert_lt(best, 0.6)
	p.queue_free()
