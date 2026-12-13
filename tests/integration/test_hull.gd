extends TestCase
## M3-08/09: plates, smash, scoring, Glass Hull, knockback event, double hits.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func _setup(extra: Dictionary = {}) -> MatchSession:
	var s := CombatHarness.session(self, extra)
	await physics_frames(5)
	return s

func _rocket(s: MatchSession, shooter: int) -> void:
	CombatHarness.give(s, shooter, &"flare_rocket")
	await CombatHarness.fire(self, s, shooter)
	await physics_frames(40)

func test_first_hit_removes_plate_second_smashes_and_scores() -> void:
	var s := await _setup()
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	await _rocket(s, a)
	assert_eq(s.combat.hull(b).plates, 1, "first hit knocks off a plate")
	assert_false(s.combat.hull(b).smashed)
	assert_eq(int(s.mode.scores[a]), 0, "no point for a plate")
	await physics_frames(30)
	await _rocket(s, a)
	assert_true(s.combat.hull(b).smashed, "second hit smashes")
	assert_eq(int(s.mode.scores[a]), 1, "+1 to the attacker")

func test_glass_hull_smashes_on_first_hit() -> void:
	var s := await _setup({"glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	await _rocket(s, a)
	assert_true(s.combat.hull(b).smashed)
	assert_eq(int(s.mode.scores[a]), 1)

func test_knockback_direction_away_from_hit() -> void:
	var s := await _setup()
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	var hits := CombatHarness.count_events(s, "hit")
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	var v_after := Vector3.ZERO
	for i in 40:
		await physics_frames(1)
		if not hits.is_empty():
			v_after = s.karts[b].ball.linear_velocity
			break
	assert_eq(hits.size(), 1)
	var knock: Vector3 = hits[0][3] if not hits.is_empty() else Vector3.ZERO
	var expected := Vector3(-1, 0, 0)  # rocket came from +X
	assert_lt(rad_to_deg(Vector3(knock.x, 0, knock.z).angle_to(expected)), 15.0, "event impulse points away")
	assert_gt(knock.y, 0.0, "has an upward part")
	assert_lt(rad_to_deg(Vector3(v_after.x, 0, v_after.z).angle_to(expected)), 15.0, "victim moves away")
	assert_gt(s.karts[b].stun_time, 0.0, "spin/stun applied")

func test_double_hit_same_tick_smashes_once_scores_once() -> void:
	var s := await _setup()
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	await _rocket(s, a)
	assert_eq(s.combat.hull(b).plates, 1)
	var smashes := CombatHarness.count_events(s, "smash")
	# Two hits in the same tick (e.g. overlapping splash).
	s.combat.try_hit(b, a, Vector3(10, 0, LANE_Z))
	s.combat.try_hit(b, a, Vector3(10, 0, LANE_Z))
	await physics_frames(1)
	assert_eq(smashes.size(), 1, "one smash")
	assert_eq(int(s.mode.scores[a]), 1, "one point")

func test_self_hit_never_scores() -> void:
	var s := await _setup()
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(5)
	assert_false(s.combat.try_hit(a, a, Vector3(12, 0, LANE_Z)), "own hit ignored")
	assert_eq(int(s.mode.scores[a]), 0)
