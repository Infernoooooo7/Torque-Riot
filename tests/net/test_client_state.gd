extends TestCase
## M3 review: a client (no simulation) keeps hull timers ticking from events alone, so its HUD
## shows the respawn countdown and the spawn shield ending.

func test_client_hull_timers_count_down() -> void:
	var c := MatchSession.new()
	add_child(c)
	c.setup(false, {"mode": "scrap_brawl"}, {})
	c.client_spawn(0, 5, "Victim", Vector3(10, 0, 34), 0.0)
	c.client_spawn(1, 6, "Killer", Vector3(-10, 0, 34), 0.0)
	c.on_event("smash", [0, 1])
	assert_near(c.combat.hull(0).respawn_left, 3.0, 0.01)
	await physics_frames(60)
	assert_near(c.combat.hull(0).respawn_left, 2.0, 0.05, "counting down on the client")
	c.on_event("respawn", [0, Vector3(0, 0, 18), 0.0])
	await physics_frames(int(2.2 * 60))
	assert_false(c.combat.hull(0).is_shielded(), "spawn shield ended on the client too")

func test_nothing_scores_after_round_end() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, 34), PI * 0.5, "A")
	var b := CombatHarness.kart(s, Vector3(-25, 0, 34), PI * 0.5, "B")
	await physics_frames(10)
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	s.mode.host_end()  # whistle while the rocket is in the air
	await physics_frames(60)
	assert_false(s.combat.hull(b).smashed, "rocket landing after the whistle does nothing")
	assert_eq(int(s.mode.scores[a]), 0)

func test_own_kart_uses_shortest_interpolation_buffer() -> void:
	var c := MatchSession.new()
	add_child(c)
	c.setup(false, {"mode": "scrap_brawl"}, {})
	c.client_spawn(0, multiplayer.get_unique_id(), "Me", Vector3(10, 0, 34), 0.0)
	c.client_spawn(1, 99, "Other", Vector3(-10, 0, 34), 0.0)
	assert_eq((c._interps[0] as SnapshotInterpolator).delay_ms, NetConstants.INTERP_DELAY_MIN_MS)
	assert_eq((c._interps[1] as SnapshotInterpolator).delay_ms, NetConstants.INTERP_DELAY_MS)
