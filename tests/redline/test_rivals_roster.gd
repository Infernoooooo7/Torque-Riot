extends TestCase
## REDLINE-RIVALS-CAST: who you race against.

func test_everybody_is_complete() -> void:
	var r := RedlineRivals.roster()
	assert_gt(r.count(), 13, "a dozen or more")
	var seen := {}
	for i in r.count():
		assert_false(seen.has(r.names[i]), "%s is there once" % r.names[i])
		seen[r.names[i]] = true
		assert_eq(str(RedlineCars.car(r.cars[i]).id), r.cars[i], "%s: a car that exists" % r.names[i])
		assert_true(Color.html_is_valid(r.paints[i]))
		for v: float in [r.skill[i], r.aggression[i], r.nitro[i], r.drift[i]]:
			assert_true(v >= 0.0 and v <= 1.0, "%s: 0..1" % r.names[i])
	for list: Array in [r.cars, r.paints, r.skill, r.aggression, r.nitro, r.drift]:
		assert_eq(list.size(), r.count())

func test_the_seed_draws_the_field() -> void:
	var r := RedlineRivals.roster()
	assert_eq(r.pick(7, 5), r.pick(7, 5), "the same seed, the same people")
	assert_ne(r.pick(7, 5).map(func(d: Dictionary) -> String: return d["name"]), r.pick(7, 6).map(func(d: Dictionary) -> String: return d["name"]))
	var names := {}
	for d in r.pick(8, 5):
		names[d["name"]] = true
	assert_eq(names.size(), 8, "nobody twice")

func test_the_careers_field_is_driven() -> void:
	var field := [{"car": "nocturne_x", "paint": "112233", "levels": {"engine": 3}}, {"car": "tanuki_s"}, {"car": "../evil", "levels": {"engine": 99}}]
	var out := RedlineRivals.roster().pick(3, 9, field)
	assert_eq(out.map(func(d: Dictionary) -> String: return d["look"]["car"]), ["nocturne_x", "tanuki_s", "brisk_rs"], "the cars asked for, junk made safe")
	assert_eq(out[0]["look"]["paint"], "112233")
	assert_eq(out[2]["look"]["levels"]["engine"], 5)
	assert_eq(RedlineRivals.roster().cars[out[0]["rival"]], "nocturne_x", "by somebody who likes that car")

func test_without_a_field_the_cars_are_close_to_yours() -> void:
	var mine := RedlineUpgrades.stats(RedlineCars.car("tanuki_s"), {}).rating
	for d in RedlineRivals.roster().pick(5, 9, [], mine):
		var theirs := RedlineUpgrades.stats(RedlineCars.car(d["look"]["car"]), {}).rating
		assert_lt(absf(float(theirs) / mine - 1.0), 0.25, "%s in a %s" % [d["name"], d["look"]["car"]])
