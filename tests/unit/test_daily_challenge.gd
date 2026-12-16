extends TestCase
## Daily Challenge (post-1.0): one seeded race a day picked from the calendar date alone (no network,
## same on every device), with the best time of the day and a streak of days played. Dates are always
## injected here: never the wall clock.

const DATE := "2026-12-16"

func test_same_date_same_challenge() -> void:
	var a := DailyChallenge.pick(DATE)
	var b := DailyChallenge.pick(DATE)
	assert_eq(a, b, "deterministic")
	assert_eq(str(a["date"]), DATE)
	for key: String in ["track", "map", "car", "weather", "bot_difficulty", "laps", "gold"]:
		assert_true(a.has(key), key)

func test_picks_stay_in_the_allowed_sets() -> void:
	var rules := DailyChallenge.RULES
	var tracks := {}
	for pair: Array in DailyChallenge.pool():
		tracks[pair[0]] = pair[1]
	assert_eq(tracks.size(), 16, "every cup circuit is in the pool")
	var day := Time.get_unix_time_from_datetime_string(DATE)
	for i in 400:
		var date := Time.get_date_string_from_unix_time(day + i * DailyChallenge.DAY_S)
		var c := DailyChallenge.pick(date)
		assert_true(tracks.has(c["track"]), "cup track %s" % c["track"])
		assert_eq(c["map"], tracks[c["track"]], "raced on its cup venue")
		assert_true(int(c["car"]) >= 0 and int(c["car"]) < Prefs.GARAGE.CARS.count(), "a roster car")
		assert_true(rules.weathers.has(c["weather"]) and RaceMode.WEATHERS.has(c["weather"]), "weather")
		assert_true(rules.bot_difficulties.has(c["bot_difficulty"]) and BotDifficulty.IDS.has(c["bot_difficulty"]))
		assert_true(int(c["laps"]) >= rules.lap_min and int(c["laps"]) <= rules.lap_max, "laps in range")
		assert_near(float(c["gold"]), DailyChallenge.gold_time(str(c["track"]), int(c["laps"])), 0.001)

func test_variety_over_many_dates() -> void:
	var seen := {"track": {}, "car": {}, "weather": {}, "bot_difficulty": {}, "laps": {}}
	var day := Time.get_unix_time_from_datetime_string(DATE)
	var repeats := 0
	var last := ""
	for i in 365:
		var c := DailyChallenge.pick(Time.get_date_string_from_unix_time(day + i * DailyChallenge.DAY_S))
		for key: String in seen:
			(seen[key] as Dictionary)[c[key]] = true
		repeats += 1 if str(c["track"]) == last else 0
		last = str(c["track"])
	assert_eq((seen["track"] as Dictionary).size(), 16, "every circuit comes up in a year")
	assert_eq((seen["car"] as Dictionary).size(), Prefs.GARAGE.CARS.count(), "every car comes up")
	assert_eq((seen["weather"] as Dictionary).size(), DailyChallenge.RULES.weathers.size())
	assert_eq((seen["bot_difficulty"] as Dictionary).size(), DailyChallenge.RULES.bot_difficulties.size())
	assert_eq((seen["laps"] as Dictionary).size(), DailyChallenge.RULES.lap_max - DailyChallenge.RULES.lap_min + 1)
	assert_lt(float(repeats), 365.0 / 8.0, "consecutive days rarely repeat a circuit (%d)" % repeats)

func test_gold_comes_from_the_track_and_laps() -> void:
	var short := DailyChallenge.gold_time("dune_sprint", 2)
	assert_gt(short, 0.0)
	assert_gt(DailyChallenge.gold_time("dune_sprint", 3), short, "more laps, more time")
	var len_a := TrackPath.new(load("res://data/tracks/dune_sprint.tres") as TrackDef).length
	var len_b := TrackPath.new(load("res://data/tracks/orbit_ring.tres") as TrackDef).length
	var ga := DailyChallenge.gold_time("dune_sprint", 3)
	var gb := DailyChallenge.gold_time("orbit_ring", 3)
	assert_eq(len_a < len_b, ga < gb, "a longer circuit has a slower gold")

func test_race_settings_carry_the_challenge() -> void:
	var c := DailyChallenge.pick(DATE)
	var s := DailyChallenge.race_settings(c)
	assert_eq(s["mode"], "race")
	assert_eq(s["track"], c["track"])
	assert_eq(s["map"], c["map"])
	assert_eq(s["weather"], c["weather"])
	assert_eq(s["bot_difficulty"], c["bot_difficulty"])
	assert_eq(int(s["race_laps"]), int(c["laps"]))
	assert_eq(str(s["daily_date"]), DATE)
	assert_eq(int(s["daily_car"]), int(c["car"]))
	assert_eq(str(s.get("cup", "")), "", "one race, not a cup")

func test_streak_same_day_next_day_and_gap() -> void:
	var st := DailyChallenge.record({}, "2026-12-16", 80.0)
	assert_eq(DailyChallenge.streak_on(st, "2026-12-16"), 1, "first finish")
	assert_near(DailyChallenge.best_on(st, "2026-12-16"), 80.0, 0.001)
	st = DailyChallenge.record(st, "2026-12-16", 90.0)
	assert_eq(DailyChallenge.streak_on(st, "2026-12-16"), 1, "twice the same day: still 1")
	assert_near(DailyChallenge.best_on(st, "2026-12-16"), 80.0, 0.001, "a slower run keeps the best")
	st = DailyChallenge.record(st, "2026-12-16", 75.5)
	assert_near(DailyChallenge.best_on(st, "2026-12-16"), 75.5, 0.001, "a faster run is the new best")
	st = DailyChallenge.record(st, "2026-12-17", 70.0)
	assert_eq(DailyChallenge.streak_on(st, "2026-12-17"), 2, "next day")
	assert_eq(DailyChallenge.streak_on(st, "2026-12-18"), 2, "still alive the day after, before playing")
	assert_eq(DailyChallenge.streak_on(st, "2026-12-19"), 0, "a missed day breaks it")
	assert_near(DailyChallenge.best_on(st, "2026-12-18"), 0.0, 0.001, "no best yet that day")
	st = DailyChallenge.record(st, "2026-12-19", 70.0)
	assert_eq(DailyChallenge.streak_on(st, "2026-12-19"), 1, "after a gap it starts again at 1")
	st = DailyChallenge.record(st, "2026-12-31", 70.0)
	st = DailyChallenge.record(st, "2027-01-01", 70.0)
	assert_eq(DailyChallenge.streak_on(st, "2027-01-01"), 2, "across a year end")

func test_old_days_are_pruned() -> void:
	var st := {}
	var day := Time.get_unix_time_from_datetime_string(DATE)
	for i in DailyChallenge.KEEP_DAYS + 10:
		st = DailyChallenge.record(st, Time.get_date_string_from_unix_time(day + i * DailyChallenge.DAY_S), 60.0)
	assert_eq((st["best"] as Dictionary).size(), DailyChallenge.KEEP_DAYS, "a small file")
	assert_eq(int(st["streak"]), DailyChallenge.KEEP_DAYS + 10, "the streak keeps counting")

func test_save_finish_writes_prefs() -> void:
	Prefs.set_value("profile", "daily", {})
	var r := DailyChallenge.save_finish("2026-12-16", 81.25)
	assert_true(bool(r["new_best"]))
	assert_near(DailyChallenge.best_on(DailyChallenge.load_state(), "2026-12-16"), 81.25, 0.001)
	r = DailyChallenge.save_finish("2026-12-16", 85.0)
	assert_false(bool(r["new_best"]))
	Prefs.set_value("profile", "daily", {})
