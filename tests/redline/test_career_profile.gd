extends TestCase
## REDLINE career save: buying, upgrades, paint, rewards, stars, and a file that survives junk.

func before_each() -> void:
	RedlineCareerHarness.fresh()

func after_each() -> void:
	RedlineCareerHarness.restore()

func test_a_new_player_owns_the_first_car_only() -> void:
	var first := str(RedlineCars.cars()[0].id)
	assert_eq(RedlineProfile.owned.size(), 1)
	assert_eq(RedlineProfile.selected, first)
	assert_eq(RedlineProfile.credits, RedlineRewards.ECONOMY.start_credits)
	assert_eq(RedlineProfile.player_look()["car"], first)

func test_buying_takes_credits_and_is_kept() -> void:
	assert_false(RedlineProfile.buy("tanuki_s"), "too poor")
	RedlineCareerHarness.give(10000)
	assert_true(RedlineProfile.buy("tanuki_s"))
	assert_eq(RedlineProfile.credits, 1000)
	assert_eq(RedlineProfile.selected, "tanuki_s", "a new car is taken straight away")
	assert_false(RedlineProfile.buy("tanuki_s"), "not twice")
	assert_false(RedlineProfile.buy("no_such_car"))
	RedlineCareerHarness.reopen()
	assert_true(RedlineProfile.owns("tanuki_s"), "kept after a restart")
	assert_eq(RedlineProfile.credits, 1000)

func test_upgrades_cost_and_stop_at_the_top() -> void:
	assert_false(RedlineProfile.upgrade("brisk_rs", "engine"), "too poor")
	assert_false(RedlineProfile.upgrade("tanuki_s", "engine"), "not my car")
	RedlineCareerHarness.give(1_000_000)
	var spent := 0
	for i in 5:
		spent += RedlineProfile.upgrade_cost("brisk_rs", "engine")
		assert_true(RedlineProfile.upgrade("brisk_rs", "engine"))
	assert_false(RedlineProfile.upgrade("brisk_rs", "engine"), "level 5 is the top")
	assert_eq(RedlineProfile.credits, 1_000_000 - spent)
	RedlineCareerHarness.reopen()
	assert_eq(int(RedlineProfile.levels("brisk_rs")["engine"]), 5)

func test_paint_is_per_car_and_sent_with_the_look() -> void:
	RedlineProfile.set_paint("brisk_rs", Color("123456"))
	RedlineCareerHarness.reopen()
	assert_eq(RedlineProfile.player_look()["paint"], "123456")
	assert_eq(RedlineProfile.paint("tanuki_s"), RedlineCars.car("tanuki_s").default_paint, "others keep theirs")
	var sent := Prefs.GARAGE.sanitize(Prefs.look())
	assert_eq(sent[RedlineCars.LOOK_KEY]["paint"], "123456", "sent over LAN with the kart look")

func test_junk_files_start_fresh_and_are_set_aside() -> void:
	for junk: PackedByteArray in ["not a save".to_utf8_buffer(), PackedByteArray([255, 0, 7, 200]), "[1, 2]".to_utf8_buffer(), "{\"credits\":".to_utf8_buffer()]:
		RedlineCareerHarness.fresh()
		var f := FileAccess.open(RedlineCareerHarness.CAREER, FileAccess.WRITE)
		f.store_buffer(junk)
		f.close()
		assert_eq(RedlineProfile.credits, RedlineRewards.ECONOMY.start_credits)
		assert_true(FileAccess.file_exists(RedlineCareerHarness.CAREER + ".bad"), "the damaged file is kept aside")
		RedlineProfile.set_paint("brisk_rs", Color.RED)
		RedlineCareerHarness.reopen()
		assert_eq(RedlineProfile.paint("brisk_rs"), Color.RED, "and saving works again")

func test_out_of_range_values_are_dropped() -> void:
	var d := RedlineSave.clean({"credits": -5, "owned": ["tanuki_s", "evil", 7], "selected": "solenne_w16", "levels": {"brisk_rs": {"engine": 99}, "evil": {}},
		"paint": {"brisk_rs": "zzz"}, "events": {"c1_1": {"stars": 255, "best": -2}, "nope": {}}, "races": "x"})
	assert_eq(d["credits"], 0)
	assert_eq((d["owned"] as Array).size(), 2)
	assert_eq(d["selected"], "brisk_rs", "a car that is not owned cannot be selected")
	assert_eq(d["levels"]["brisk_rs"]["engine"], 5)
	assert_false((d["paint"] as Dictionary).has("brisk_rs"))
	assert_eq(d["events"]["c1_1"], {"stars": 7, "best": 0})
	assert_false((d["events"] as Dictionary).has("nope"))

func test_an_unfinished_write_does_not_lose_the_save() -> void:
	RedlineCareerHarness.give(777)
	RedlineProfile.select("brisk_rs")
	var f := FileAccess.open(RedlineCareerHarness.CAREER + ".tmp", FileAccess.WRITE)
	f.store_string("{\"credi")
	f.close()
	RedlineCareerHarness.reopen()
	assert_eq(RedlineProfile.credits, 777)

func test_rewards_pay_place_bonuses_and_first_win() -> void:
	var e := RedlineCareer.DEF.events[0]
	var r := {"event": e.id, "prize": e.prize, "place": 1, "finished": true, "time": 60.0, "drift_m": e.goal_value, "near_misses": 2, "clean": true, "rating": e.rating_cap}
	var receipt := RedlineProfile.award(r)
	assert_eq(receipt["total"], RedlineProfile.credits - RedlineRewards.ECONOMY.start_credits)
	assert_eq(receipt["stars"], 7, "all three stars")
	assert_true(receipt["first_win"])
	assert_true(receipt["opened_event"], "the next event opened")
	var labels := str(receipt["lines"])
	for want: String in ["1st place", "First win", "3 new stars", "Clean race", "Drift", "2 near misses"]:
		assert_true(labels.contains(want), want)
	var again := RedlineProfile.award(r)
	assert_lt(float(again["total"]), float(receipt["total"]) * 0.7, "a repeat pays less")
	assert_eq(again["new_stars"], 0)
	RedlineCareerHarness.reopen()
	assert_eq(RedlineCareer.stars_of(RedlineProfile.progress(), e.id), 7, "saved")

func test_a_worse_place_pays_less_and_dnf_least() -> void:
	var last := INF
	for place in range(1, 9):
		var pay := float(RedlineRewards.total(RedlineRewards.lines({"place": place, "finished": true}, 10000)))
		assert_lt(pay, last, "place %d" % place)
		last = pay
	assert_lt(float(RedlineRewards.total(RedlineRewards.lines({"place": 1, "finished": false}, 10000))), last, "not finished")

func test_events_open_in_order() -> void:
	var list := RedlineCareer.events(0)
	assert_true(RedlineProfile.event_open(list[0]))
	assert_false(RedlineProfile.event_open(list[1]), "finish the first one first")
	RedlineProfile.award({"event": list[0].id, "prize": 100, "place": 4, "finished": true})
	assert_false(RedlineProfile.event_open(list[1]), "4th is not enough")
	RedlineProfile.award({"event": list[0].id, "prize": 100, "place": 3, "finished": true})
	assert_true(RedlineProfile.event_open(list[1]), "3rd is")
	assert_false(RedlineProfile.chapter_open(1), "the next chapter needs stars")

func test_career_data_is_complete() -> void:
	assert_eq(RedlineCareer.DEF.events.size(), 25)
	var ids := {}
	var last := 0
	for e in RedlineCareer.DEF.events:
		assert_false(ids.has(e.id), "%s once" % e.id)
		ids[e.id] = true
		assert_gt(e.prize, last, "%s: prizes grow" % e.id)
		last = e.prize
		assert_true(RaceMode.WEATHERS.has(e.weather) and BotDifficulty.IDS.has(e.difficulty), e.id)
		assert_eq(RedlineCareer.goal_texts(e).size(), 3)
		assert_false(RedlineCareer.goal_texts(e)[1].is_empty(), "%s: a goal" % e.id)
		var possible := RedlineCars.cars().any(func(c: RedlineCarSpec) -> bool:
			return RedlineCareer.car_allowed(e, c) and RedlineUpgrades.stats(c, {}).rating <= e.rating_cap)
		assert_true(possible, "%s: some allowed car is under the rating cap" % e.id)
	for c in RedlineCareer.DEF.chapter_names.size():
		assert_eq(RedlineCareer.events(c).size(), 5)
		assert_true(RedlineCareer.DEF.chapter_stars[c] <= c * 5 * 3, "chapter %d can be opened" % c)
