extends TestCase
## REDLINE-SHOW-CALLOUTS: callouts merge instead of spamming, and the watcher measures drifts and air.

var _tuning: RedlineShowTuning = preload("res://data/redline/show.tres")

func _c() -> RedlineCallouts:
	return RedlineCallouts.new(_tuning)

func test_same_kind_counts_up() -> void:
	var c := _c()
	c.land(&"near_miss")
	c.tick(0.5)
	c.land(&"near_miss")
	c.land(&"near_miss")
	assert_eq(c.entries.size(), 1, "one line")
	assert_eq(RedlineCallouts.text(c.entries[0]), "NEAR MISS  x3")
	assert_eq(c.combo, 3)

func test_rows_are_limited_and_a_live_one_stays() -> void:
	var c := _c()
	c.run(&"drift", 20.0)
	for k: StringName in [&"near_miss", &"air", &"pass", &"draft"]:
		c.land(k, 1.0)
	assert_eq(c.entries.size(), _tuning.callout_rows)
	assert_true(c.find(&"drift") != null, "the drift under way is not pushed out")

func test_nitro_is_credited() -> void:
	var c := _c()
	c.earn(&"drift", 0.5)
	assert_eq(c.nitro_total, 0.0, "no callout up: a trickle says nothing")
	c.run(&"drift", 30.0)
	for i in 10:
		c.earn(&"drift", 0.01)
	assert_near(c.find(&"drift").nitro, 0.1, 0.0001)
	assert_near(c.nitro_total, 0.1, 0.0001)

func test_a_chain_ends_when_it_goes_quiet() -> void:
	var c := _c()
	c.run(&"drift", 30.0)
	for i in 300:
		c.tick(1.0 / 60.0)
	assert_eq(c.entries.size(), 1, "still drifting")
	c.stop(&"drift")
	for i in 300:
		c.tick(1.0 / 60.0)
	assert_eq(c.entries.size(), 0)
	assert_eq(c.combo, 0)

func test_the_watcher_measures_a_drift_and_a_jump() -> void:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": "proving_ground", "bots": 1, "seed": 7, "map": "harbor", "race_laps": 1}, {1: {"name": "T"}})
	s.set_physics_process(false)
	var w := RedlineRaceWatch.new()
	add_child(w)
	w.setup(s, _tuning)
	w.set_physics_process(false)
	var k := s.karts[0] as RedlineCar
	w._bind(k)
	k.ball.linear_velocity = k.forward_dir() * 40.0
	k.drift_dir = 1
	for i in 60:
		w.observe(k, true, false, 1.0 / 60.0)
	assert_near(w.drift_m, 40.0, 0.01, "a second at 40 m/s")
	assert_near(w.callouts.find(&"drift").amount, 40.0, 0.01, "and the callout says the same")
	k.drift_dir = 0
	for i in 60:
		w.observe(k, false, false, 1.0 / 60.0)
	w.observe(k, true, false, 1.0 / 60.0)
	assert_near(w.air_s, 1.0, 0.02)
	assert_true(w.callouts.find(&"air") != null)
	assert_near(w.top_speed, 40.0, 0.01)
	w._on_nitro_gained(&"near_miss", 0.05)
	assert_eq(w.near_misses, 0 if k.has_signal(&"near_miss") else 1, "counted once, by whichever signal the car has")
	w.queue_free()
	s.queue_free()

func test_clean_passes_only() -> void:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": Redline.MODE, "track": "proving_ground", "bots": 2, "seed": 7, "map": "harbor", "race_laps": 1}, {1: {"name": "T"}})
	s.set_physics_process(false)
	var w := RedlineRaceWatch.new()
	add_child(w)
	w.setup(s, _tuning)
	w.set_physics_process(false)
	s.on_event("race_go", [])
	(s.mode as RaceMode).race_time = 20.0
	s.on_event("race_pos", [1, 2, 0])
	w._on_car_hit(s.karts[2], 5.0)
	s.on_event("race_pos", [1, 0, 2])
	assert_eq(w.passes, 1)
	assert_true(w.callouts.find(&"pass") == null, "I barged past: not clean")
	s.on_event("race_pos", [0, 1, 2])
	assert_eq(w.callouts.find(&"pass").count, 1, "clean")
	w.queue_free()
	s.queue_free()
