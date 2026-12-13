extends TestCase
## M3-14: bots seek crates, chase targets, fire when aligned and stay in the arena.

const ARENA_HALF := 40.0

func test_four_bots_sixty_seconds() -> void:
	var s := CombatHarness.session(self, {"bots": 4, "seed": 31})
	var crates := CombatHarness.count_events(s, "crate_taken")
	var fired := CombatHarness.count_events(s, "fired")
	var hits := CombatHarness.count_events(s, "hit")
	var worst_y := INF
	var outside := 0
	for i in 3600:
		await physics_frames(1)
		for k: Kart in s.karts.values():
			if k.disabled:
				continue
			var p := k.get_kart_position()
			worst_y = minf(worst_y, p.y)
			if absf(p.x) > ARENA_HALF or absf(p.z) > ARENA_HALF:
				outside += 1
	assert_true(crates.size() >= 3, "crates picked: %d" % crates.size())
	assert_true(fired.size() >= 2, "weapons fired: %d" % fired.size())
	assert_true(hits.size() >= 1, "hits landed: %d" % hits.size())
	assert_gt(worst_y, -0.5, "never fell through")
	assert_eq(outside, 0, "never left the arena")
