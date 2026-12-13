extends TestCase
## M3-15: a headless 8-bot, 3-minute Scrap Brawl finishes with a valid winner and no errors
## (the runner fails the test on any engine/script error).

func test_eight_bots_three_minutes() -> void:
	var s := CombatHarness.session(self, {"bots": 8, "seed": 2026})
	assert_eq(s.karts.size(), 8)
	var ended := CombatHarness.count_events(s, "round_end")
	var smashes := CombatHarness.count_events(s, "smash")
	var score_events := CombatHarness.count_events(s, "score")
	var ticks := 0
	var limit := int((s.mode.def.round_time + 2.0) * 60.0)
	while ended.is_empty() and ticks < limit:
		await physics_frames(60)
		ticks += 60
	assert_eq(ended.size(), 1, "round ended")
	assert_true(s.mode.over)
	var standings: Array = ended[0][0] if not ended.is_empty() else []
	assert_eq(standings.size(), 8, "everyone ranked")
	# Final standings must equal the last score event per kart (smash +1, crown +2, ghost steals).
	var last := {}
	for ev: Array in score_events:
		last[int(ev[0])] = int(ev[1])
	for row: Array in standings:
		assert_eq(int(row[2]), int(last.get(int(row[0]), 0)), "standing for kart %d matches its score events" % row[0])
	var credited := 0
	for sm: Array in smashes:
		if int(sm[1]) >= 0 and int(sm[1]) != int(sm[0]):
			credited += 1
	assert_gt(float(credited), 0.0, "bots actually smashed each other")
	var w := s.mode.winner_id()
	assert_true(w >= 0 and s.karts.has(w), "valid winner")
	assert_eq(int(standings[0][0]) if standings.size() > 0 else -1, w)
	if not standings.is_empty() and standings.size() > 1:
		assert_true(int(standings[0][2]) >= int(standings[1][2]), "sorted best first")
	var awards: Dictionary = ended[0][1] if not ended.is_empty() else {}
	assert_true(awards.has("Most Smashes"), "award given")
