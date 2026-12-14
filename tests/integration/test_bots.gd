extends TestCase
## M3-14: bots seek crates, chase targets, fire when aligned and stay in the arena.
## M6-07: M6 bots (level 2) score more smashes than M3 bots (level 1) over seeded headless
## matches. Both levels race in the same matches (3 v 3), alternating spawn slots per seed.
## 15 seeds (the acceptance asks for 5; one match is noisy, so the mean is taken over 15).

const SEEDS: Array[int] = [11, 22, 33, 44, 55, 66, 77, 88, 99, 110, 121, 132, 143, 154, 165]
const ROUND_S := 90.0

func _init() -> void:
	timeout_s = 600.0

func test_four_bots_sixty_seconds() -> void:
	var s := CombatHarness.session(self, {"bots": 4, "seed": 31})
	var crates := CombatHarness.count_events(s, "crate_taken")
	var fired := CombatHarness.count_events(s, "fired")
	var hits := CombatHarness.count_events(s, "hit")
	var worst_y := INF
	var outside := 0
	var arena_half: float = s.arena.tiles * s.arena.tile_size * 0.5  # walls (yard grew 2026-12-14)
	for i in 3600:
		await physics_frames(1)
		for k: Kart in s.karts.values():
			if k.disabled:
				continue
			var p := k.get_kart_position()
			worst_y = minf(worst_y, p.y)
			if absf(p.x) > arena_half or absf(p.z) > arena_half:
				outside += 1
	assert_true(crates.size() >= 3, "crates picked: %d" % crates.size())
	assert_true(fired.size() >= 2, "weapons fired: %d" % fired.size())
	assert_true(hits.size() >= 1, "hits landed: %d" % hits.size())
	assert_gt(worst_y, -0.5, "never fell through")
	assert_eq(outside, 0, "never left the arena")

func test_m6_bots_beat_m3_bots() -> void:
	var by_level := {1: 0, 2: 0}
	var per_match: Array = []
	for i in SEEDS.size():
		seed(SEEDS[i])  # global RNG too, so the result doesn't depend on which tests ran before
		var s := MatchSession.new()
		add_child(s)
		s.setup(true, {"mode": "scrap_brawl", "bots": 6, "seed": SEEDS[i], "round_time": ROUND_S,
			"score_limits": {"scrap_brawl": 0}}, {})
		var level := {}
		for id: int in s._bots:
			level[id] = 2 if (id + i) % 2 == 0 else 1
			(s._bots[id] as BotDriver).level = level[id]
		var counts := {1: 0, 2: 0}
		s.combat.kart_smashed.connect(func(_victim: int, attacker: int) -> void:
			if level.has(attacker):
				counts[level[attacker]] += 1)
		var done := [false]
		s.mode.round_ended.connect(func(_st: Array, _aw: Dictionary) -> void: done[0] = true)
		var ticks := 0
		while not done[0] and ticks < int(ROUND_S * 60.0) + 120:
			await get_tree().physics_frame
			ticks += 1
		per_match.append([counts[2], counts[1]])
		by_level[1] += counts[1]
		by_level[2] += counts[2]
		s.queue_free()
		await get_tree().process_frame
	var m6 := float(by_level[2]) / SEEDS.size()
	var m3 := float(by_level[1]) / SEEDS.size()
	print("BOTS mean smashes per match: M6=%.1f M3=%.1f per match [m6, m3]=%s" % [m6, m3, per_match])
	assert_gt(m3 + m6, 5.0, "bots actually fight")
	assert_gt(m6, m3, "M6 bots out-smash M3 bots on average")
