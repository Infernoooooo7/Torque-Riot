extends TestCase
## REDLINE-RULES-RESULTS: a whole short race driven by InputFrames, from the lights to the rewards
## screen: the numbers on it are the ones the host measured.

func _init() -> void:
	timeout_s = 110.0

func before_each() -> void:
	RedlineCareerHarness.fresh()
	Prefs.set_value("profile", "howto_seen", 99)
	Prefs.set_value("profile", "practice_mode", Redline.MODE)

func after_each() -> void:
	RedlineCareerHarness.restore()
	Prefs.set_value("profile", "howto_seen", 0)
	Prefs.set_value("profile", "practice_mode", "scrap_brawl")

func test_a_driven_race_ends_on_the_rewards() -> void:
	var look := {"car": "falcata_v10", "paint": "aa2211", "levels": {"engine": 2}}
	Redline.pending = RedlineCareer.quick_race("glacier_pass", 1, 3, "easy", "clear", look, 17)
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await physics_frames(2)
	var s: MatchSession = d.get("session")
	var mode := s.mode as RedlineMode
	var me := s.local_kart_id
	var car := s.karts[me] as RedlineCar
	assert_eq(str(car.spec.id), "falcata_v10")
	var brain := RedlineDriver.new(s.arena.get_waypoints())
	brain.setup_race(s, me, 11)
	brain.apply_difficulty(BotDifficulty.get_def("hard"))
	s.input_source = func(tick: int) -> InputFrame:
		return brain.think(car, tick) if mode.go else InputFrame.make(1.0 if mode.countdown_left < 0.5 else 0.0)
	# The test's own stopwatch and speedometer.
	var top := 0.0
	var slid := 0.0
	var time := 0.0
	while not mode.go:
		await physics_frames(1)
	while not bool(mode.state(me)["finished"]) and time < 200.0:
		await physics_frames(1)
		time += 1.0 / 60.0
		if not bool(mode.state(me)["finished"]):
			top = maxf(top, car.get_velocity().length() * 3.6)
			slid += car.get_velocity().length() / 60.0 if car.is_drifting() and car.grounded else 0.0
	var r := mode.result_for(me)
	print("  driven: ", r)
	for key: String in ["place", "time", "best_lap", "top_speed", "drift_m", "near_misses", "air_s", "nitro_uses", "clean", "finished"]:
		assert_true(r.has(key), key)
	assert_true(r["finished"])
	assert_near(r["time"], time, 0.1)
	assert_near(r["top_speed"], top, 6.0, "km/h")
	assert_near(r["drift_m"], slid, 15.0)
	assert_gt(r["nitro_uses"], 0)
	assert_lt(r["best_lap"], r["time"] + 0.01)
	assert_eq(r["place"], mode.finish_order.find(me) + 1)
	# After the flag the car drives itself, slower, and the others get their time.
	var hold := 0
	while not mode.over and hold < 60 * 60:
		await physics_frames(1)
		hold += 1
	assert_true(mode.over, "the race ends")
	assert_lt(hold / 60.0, RedlineMode.RULES.humans_done_grace + 1.0, "without a long wait")
	assert_eq(mode.result_for(me), r, "the result is what it was at the line")
	assert_eq(mode.results.size(), s.karts.size(), "one for everybody")
	assert_false(mode.awards().has("Most Smashes"), "racing awards only")
	assert_true(mode.awards().has("Top Speed"))
	assert_eq(mode.race_rows().size(), s.karts.size())
	for i in 10:  # the HUD's finish card first, then the rewards
		await get_tree().process_frame
	var hud: Hud = s.hud
	if hud.results == null and hud.get("card") != null:
		(hud.get("card") as Object).emit_signal("closed")
		await get_tree().process_frame
	var screen := hud.results as RedlineRewardsScreen
	assert_true(screen != null, "the rewards screen")
	if screen != null:
		assert_eq(screen.receipt["place"], r["place"])
		assert_near(screen.receipt["time"], r["time"], 0.001)
		assert_gt(screen.receipt["total"], 0, "paid")
		assert_true(RedlineCareerHarness.texts(screen).contains("%d km/h" % roundi(r["top_speed"])), "top speed in km/h")
		var says := RedlineCareerHarness.texts(screen)
		assert_eq(says.contains("Clean race"), r["clean"], "clean race paid only when it was")
	d.queue_free()
