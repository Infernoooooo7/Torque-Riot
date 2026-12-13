extends TestCase
## M3-11: round ends on time or at the score limit; winner = most smashes; results data.
## Scoring-rule tests apply host hit events directly (they test the mode's rules, not driving);
## input-driven smashes are covered by test_weapons/test_hull/test_full_match.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func test_round_ends_on_time() -> void:
	var s := CombatHarness.session(self, {"round_time": 3.0})
	CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var ended := CombatHarness.count_events(s, "round_end")
	var clocks := CombatHarness.count_events(s, "round")
	await physics_frames(int(3.2 * 60))
	assert_eq(ended.size(), 1, "ended after 3 s")
	assert_gt(float(clocks.size()), 1.0, "clock ticked to clients")
	assert_eq(s.mode.time_left, 0.0)

func test_score_limit_ends_round_with_winner() -> void:
	var s := CombatHarness.session(self, {"score_limit": 2, "glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	var ended := CombatHarness.count_events(s, "round_end")
	for i in 2:
		assert_true(s.combat.try_hit(b, a, Vector3(10, 0, LANE_Z)), "hit %d landed" % i)
		await physics_frames(int(5.2 * 60))  # 3 s respawn + 2 s spawn shield
	assert_eq(ended.size(), 1, "score limit reached")
	assert_eq(s.mode.winner_id(), a)
	var standings: Array = ended[0][0]
	assert_eq(str(standings[0][1]), "A")
	assert_eq(int(standings[0][2]), 2)
	assert_eq((ended[0][1] as Dictionary).get("Most Smashes"), "A")

func test_best_revenge_award() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	s.combat.try_hit(b, a, Vector3(10, 0, LANE_Z))  # A smashes B
	await physics_frames(int(5.5 * 60))  # B respawns, shield over
	s.combat.try_hit(a, b, s.karts[b].get_kart_position())  # B smashes A back: revenge
	await physics_frames(2)
	assert_eq(s.mode.awards().get("Best Revenge"), "B")

func test_round_over_freezes_play() -> void:
	var s := CombatHarness.session(self, {"round_time": 1.0})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(int(1.2 * 60))
	var p0: Vector3 = s.karts[a].get_kart_position()
	await CombatHarness.frames(self, s, a, InputFrame.make(1.0), 60)
	assert_lt(p0.distance_to(s.karts[a].get_kart_position()), 0.5, "no driving after the round ends")
