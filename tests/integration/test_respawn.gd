extends TestCase
## M3-10: smashed karts respawn after 3 s with a 2 s spawn shield; no firing while smashed.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func test_respawn_at_3s_with_2s_shield() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	var respawns := CombatHarness.count_events(s, "respawn")
	var smash_tick := [-1]
	s.event_applied.connect(func(k: String, _a: Array) -> void:
		if k == "smash":
			smash_tick[0] = s.tick)
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	await physics_frames(30)
	assert_true(s.combat.hull(b).smashed)
	assert_true(s.karts[b].ghost, "smashed kart is a Wreck Echo ghost until respawn")
	assert_eq(s.karts[b].ball.collision_layer, 0, "ghost doesn't block other karts")
	while respawns.is_empty() and s.tick - smash_tick[0] < 400:
		await physics_frames(1)
	var waited: float = (s.tick - int(smash_tick[0])) / 60.0
	assert_near(waited, 3.0, 0.05, "respawned after %.2f s" % waited)
	assert_false(s.combat.hull(b).smashed)
	assert_eq(s.combat.hull(b).plates, s.mode.def.hull_plates, "plates restored")
	assert_true(s.karts[b].visual.visible)
	assert_false(s.karts[b].ghost, "solid again after respawn")
	assert_true(s.combat.hull(b).is_shielded(), "spawn shield on")
	# Shield blocks hits for 2 s...
	assert_false(s.combat.try_hit(b, a, s.karts[b].get_kart_position() + Vector3(3, 0, 0)), "blocked while shielded")
	await physics_frames(int(1.9 * 60))
	assert_true(s.combat.hull(b).is_shielded(), "still shielded at 1.9 s")
	await physics_frames(int(0.2 * 60))
	assert_false(s.combat.hull(b).is_shielded(), "shield gone after 2 s")
	assert_true(s.combat.try_hit(b, a, s.karts[b].get_kart_position() + Vector3(3, 0, 0)), "hits land again")

func test_smashed_kart_loses_weapon_and_cannot_fire() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	CombatHarness.give(s, b, &"rivet_spitter")
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	await physics_frames(30)
	assert_true(s.combat.hull(b).smashed)
	assert_eq(s.combat.hull(b).weapon, &"", "weapon lost on smash")
	var fired := CombatHarness.count_events(s, "fired")
	await CombatHarness.fire(self, s, b)
	assert_eq(fired.size(), 0, "no firing while smashed")
