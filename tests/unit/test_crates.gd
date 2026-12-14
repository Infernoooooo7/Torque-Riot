extends TestCase
## M3-01: Scrap Crates — seeded rarity-weighted rolls, pickup, respawn (12 s: owner decision
## 2026-12-14 with the bigger yard; was 5 s, before that ~10 s).

func _pool() -> Array[StringName]:
	var p: Array[StringName] = []
	for w: StringName in CombatSystem.WEAPON_DEFS:
		p.append(w)
	return p

func test_same_seed_same_sequence() -> void:
	var r1 := RandomNumberGenerator.new()
	var r2 := RandomNumberGenerator.new()
	r1.seed = 99
	r2.seed = 99
	for i in 50:
		assert_eq(CombatSystem.roll_weapon(r1, _pool()), CombatSystem.roll_weapon(r2, _pool()))

func test_distribution_matches_weights() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	var pool := _pool()
	var counts := {}
	var n := 10000
	for i in n:
		var w := CombatSystem.roll_weapon(r, pool)
		counts[w] = int(counts.get(w, 0)) + 1
	var total := 0.0
	for w in pool:
		total += CombatSystem.weapon_def(w).rarity_weight
	for w in pool:
		var expected := CombatSystem.weapon_def(w).rarity_weight / total
		var got := float(counts.get(w, 0)) / n
		assert_near(got, expected, 0.03, "%s: %.3f vs %.3f" % [w, got, expected])

func test_pickup_and_respawn_after_12s() -> void:
	var s := CombatHarness.session(self)
	var crate_pos: Vector3 = s.arena.get_crate_points()[1]  # (0, 0, 12) before layout scaling
	var k := CombatHarness.kart(s, crate_pos + Vector3(0, 0, 8), 0.0, "K")
	await physics_frames(5)
	var taken := CombatHarness.count_events(s, "crate_taken")
	var ready := CombatHarness.count_events(s, "crate_ready")
	await CombatHarness.frames(self, s, k, InputFrame.make(0.6), 60)
	assert_eq(taken.size(), 1, "drove over the crate")
	assert_ne(s.combat.hull(k).weapon, &"", "holding a weapon")
	assert_false(bool(s.combat.crates[1]["active"]), "crate gone")
	var t0 := s.tick
	await CombatHarness.frames(self, s, k, InputFrame.new(), 1)
	while ready.is_empty() and s.tick - t0 < 1000:
		await physics_frames(1)
	assert_near((s.tick - t0) / 60.0, 12.0, 0.1, "crate back after ~12 s")

func test_kart_holding_weapon_leaves_crate() -> void:
	var s := CombatHarness.session(self)
	var crate_pos: Vector3 = s.arena.get_crate_points()[1]
	var k := CombatHarness.kart(s, crate_pos + Vector3(0, 0, 8), 0.0, "K")
	await physics_frames(5)
	CombatHarness.give(s, k, &"bait_crate")
	await CombatHarness.frames(self, s, k, InputFrame.make(0.6), 60)
	assert_true(bool(s.combat.crates[1]["active"]), "crate left for others")
	assert_eq(s.combat.hull(k).weapon, &"bait_crate")
