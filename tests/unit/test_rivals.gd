extends TestCase
## 1.0.16: bots are named rivals (original characters), each with a signature car and paint job, so the
## standings, kill feed and podium read like a field of drivers rather than "Bot 1..7".

func test_the_rival_roster() -> void:
	var r := RivalRoster.get_roster()
	assert_gt(float(r.count()), float(NetConstants.MAX_KARTS - 1), "enough rivals for a full grid")
	var seen := {}
	var cars := {}
	for i in r.count():
		var n := r.names[i]
		assert_false(seen.has(n), "%s is unique" % n)
		seen[n] = true
		assert_true(n.length() <= RacePanel.TOWER_NAME, "%s fits the standings" % n)
		assert_false(n.begins_with("Bot"), n)
		var car := Prefs.GARAGE.CARS.index_of(r.cars[i])
		assert_true(car >= 0, "%s drives a real car (%s)" % [n, r.cars[i]])
		cars[car] = true
		var look := r.look(i)
		assert_eq(Prefs.GARAGE.sanitize(look), look, "%s: a valid look" % n)
		assert_eq(int(look["car"]), car)
	assert_eq(cars.size(), Prefs.GARAGE.CARS.count(), "every car has a rival driving it")

func test_a_match_picks_its_rivals_from_the_seed() -> void:
	var r := RivalRoster.get_roster()
	var a := r.pick(7, 1234)
	assert_eq(a, r.pick(7, 1234), "same seed, same field (host and LAN peers agree)")
	var distinct := {}
	for i in a:
		distinct[i] = true
	assert_eq(distinct.size(), 7, "no driver twice")
	var other := false
	for s in [1, 2, 3, 4, 5]:
		other = other or r.pick(7, s) != a
	assert_true(other, "other seeds, other line-ups")

func test_bots_in_a_match_are_rivals_in_their_cars() -> void:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": "race", "bots": 5, "seed": 77}, {})
	await get_tree().physics_frame
	var r := RivalRoster.get_roster()
	var want := r.pick(5, 77)
	var bots: Array = []
	for id: int in s.karts:
		if s.owners[id] == MatchSession.BOT_OWNER:
			bots.append(id)
	assert_eq(bots.size(), 5)
	for k in bots.size():
		var id: int = bots[k]
		var i: int = want[k]
		assert_eq(str(s.names[id]), r.names[i], "bot %d is %s" % [id, r.names[i]])
		assert_eq(int((s.looks[id] as Dictionary)["car"]), Prefs.GARAGE.CARS.index_of(r.cars[i]), "%s in their own car" % r.names[i])
	s.queue_free()
