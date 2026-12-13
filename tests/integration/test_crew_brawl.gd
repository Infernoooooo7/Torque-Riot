extends TestCase
## M4-09: teams, friendly fire off, team score = sum of members, colourblind-safe team colours.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func test_teams_friendly_fire_and_team_score() -> void:
	var s := CombatHarness.session(self, {"mode": "crew_brawl", "teams": 2, "glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")       # id 0 -> team 0
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")       # id 1 -> team 1
	var c := CombatHarness.kart(s, Vector3(-20, 0, LANE_Z - 8), FACE_WEST, "C")  # id 2 -> team 0
	await physics_frames(10)
	var m := s.mode as CrewBrawl
	assert_eq(m.teams[a], m.teams[c], "A and C are crewmates")
	assert_ne(m.teams[a], m.teams[b])
	assert_false(s.combat.try_hit(c, a, Vector3(10, 0, LANE_Z)), "friendly fire is off")
	# A rockets B through input: a point for A's crew.
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	await physics_frames(40)
	assert_eq(m.team_score(m.teams[a]), 1)
	assert_eq(m.team_score(m.teams[b]), 0)
	assert_eq(s.mode.awards().get("Winning Crew"), CrewBrawl.TEAM_NAMES[m.teams[a]])
	var body := s.karts[b].visual._body_mat.albedo_color as Color
	assert_true(body.is_equal_approx(CrewBrawl.TEAM_COLORS[m.teams[b]]), "team colour on the kart")
