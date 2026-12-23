extends TestCase
## REDLINE-TICK-COST: script time of one simulated tick (60 a second) with 8 cars racing, by part.

const TICKS := 300
const BUDGET_MS := 4.0  ## all parts together on the test machine

func test_a_tick_of_eight_racing_cars() -> void:
	timeout_s = 90.0
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": "costa_alta", "bots": 7, "seed": 7, "map": "harbor"}, {1: {"name": "T"}})
	s.create_presentation(true)
	await physics_frames(60 * 9)  # past the countdown, everybody at speed
	assert_true((s.mode as RedlineMode).go)
	var cars: Array = s.karts.values()
	s.set_physics_process(false)
	for c: RedlineCar in cars:
		c.set_physics_process(false)
		c.visual.set_physics_process(false)
	var spent := {"session": 0, "cars": 0, "visuals": 0}
	var d := 1.0 / 60.0
	for i in TICKS:
		var t0 := Time.get_ticks_usec()
		s._physics_process(d)
		var t1 := Time.get_ticks_usec()
		for c: RedlineCar in cars:
			c._physics_process(d)
		var t2 := Time.get_ticks_usec()
		for c: RedlineCar in cars:
			c.visual._physics_process(d)
		spent["session"] += t1 - t0
		spent["cars"] += t2 - t1
		spent["visuals"] += Time.get_ticks_usec() - t2
		await physics_frames(1)
	var total := 0.0
	for p: String in spent:
		var ms := float(spent[p]) / 1000.0 / TICKS
		total += ms
		print("tick cost: %s %.3f ms" % [p, ms])
	print("tick cost: total %.2f ms, 8 cars" % total)
	assert_lt(total, BUDGET_MS)
	s.queue_free()
