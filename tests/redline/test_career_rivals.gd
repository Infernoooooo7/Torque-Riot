extends TestCase
## Rivals matched to the player: right strength, some spread, different cars, same for the same seed.

func _ratings(field: Array[Dictionary]) -> Array:
	return field.map(func(l: Dictionary) -> int: return RedlineField.rating_of(l))

func test_the_field_is_as_strong_as_asked() -> void:
	for rating: int in [860, 940, 1100, 1400, 1700, 2000]:
		for seed_value in 5:
			var r := _ratings(RedlineField.build(rating, 7, seed_value))
			var sum := 0
			for v: int in r:
				sum += v
				assert_near(float(v), rating, rating * 0.12, "%d: one rival" % rating)
			assert_near(sum / 7.0, rating, rating * 0.04, "%d: on average" % rating)

func test_some_rivals_are_faster_and_some_slower() -> void:
	var r := _ratings(RedlineField.build(1200, 7, 3))
	assert_gt(float(r.max() - r.min()), 1200 * 0.1)

func test_same_seed_same_field_and_other_seed_other_field() -> void:
	assert_eq(RedlineField.build(1000, 7, 42), RedlineField.build(1000, 7, 42))
	assert_ne(RedlineField.build(1000, 7, 42), RedlineField.build(1000, 7, 43))

func test_the_field_is_mixed_and_respects_the_tier() -> void:
	var cars := {}
	for l in RedlineField.build(1150, 7, 1):
		cars[l["car"]] = true
	assert_gt(cars.size(), 2, "several different cars")
	for l in RedlineField.build(1150, 7, 1, "C"):
		assert_true(["D", "C"].has(RedlineCars.car(l["car"]).tier), "only C or lower")

func test_event_rivals_lean_towards_the_player_within_limits() -> void:
	var e := RedlineCareer.DEF.events[7]
	assert_eq(RedlineCareer.field_rating(e, e.rating), e.rating)
	assert_gt(RedlineCareer.field_rating(e, e.rating + 100), e.rating)
	assert_lt(float(RedlineCareer.field_rating(e, e.rating + 100)), e.rating + 100.0, "an upgrade still helps")
	assert_near(RedlineCareer.field_rating(e, 5000), e.rating * 1.12, 1.0)

func test_equal_cars_keep_only_the_paint() -> void:
	var a := RedlineField.equal_look({"car": "solenne_w16", "paint": "ff0000", "levels": RedlineUpgrades.maxed()})
	var b := RedlineField.equal_look({"car": "brisk_rs", "paint": "00ff00", "levels": {}})
	assert_eq(RedlineField.rating_of(a), RedlineField.rating_of(b))
	assert_eq(a["car"], b["car"])
	assert_eq(a["paint"], "ff0000")

func test_every_race_setting_is_there() -> void:
	var e := RedlineCareer.DEF.events[0]
	var look := {"car": "brisk_rs", "paint": "ffffff", "levels": {}}
	var p := RedlineCareer.event_race(e, look, 5)
	assert_eq(p["event"], e.id)
	assert_eq((p["redline_field"] as Array).size(), e.bots)
	for key: String in ["track", "race_laps", "bots", "bot_difficulty", "weather", "seed", "player_look", "redline_prize"]:
		assert_true(p.has(key), key)
	assert_true(ResourceLoader.exists("res://data/redline/tracks/%s.tres" % p["track"]), "a track this build has")
	var q := RedlineCareer.quick_race("no_such_track", 3, 7, "hard", "storm", look, 5)
	assert_true(ResourceLoader.exists("res://data/redline/tracks/%s.tres" % q["track"]), "a missing track falls back")
