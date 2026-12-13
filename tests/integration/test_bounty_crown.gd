extends TestCase
## M4-06: crown on the unique leader (none on ties), +2 for smashing the holder, Crown Breaker.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func _smash_by_rocket(s: MatchSession, shooter: int) -> void:
	CombatHarness.give(s, shooter, &"flare_rocket")
	await CombatHarness.fire(self, s, shooter)
	await physics_frames(40)

func test_crown_follows_leader_ties_none_and_pays_two() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	var c := CombatHarness.kart(s, Vector3(-20, 0, LANE_Z - 6), FACE_WEST, "C")
	await physics_frames(10)
	assert_eq(s.mode.crown, -1, "nobody scored: no crown")
	await _smash_by_rocket(s, a)  # A smashes B
	assert_eq(s.mode.crown, a, "crown on the leader")
	# C (0 pts) smashes the crowned A: +2, and A loses the crown to... C (2 > 1).
	s.combat.try_hit(a, c, s.karts[c].get_kart_position())
	await physics_frames(2)
	assert_eq(int(s.mode.scores[c]), 2, "+2 for smashing the crown")
	assert_eq(s.mode.crown, c, "crown moved instantly")
	assert_eq(s.mode.awards().get("Crown Breaker"), "C")

func test_tie_removes_crown() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	s.combat.try_hit(b, a, Vector3(10, 0, LANE_Z))  # A: 1
	await physics_frames(int(5.2 * 60))
	s.combat.try_hit(a, b, s.karts[b].get_kart_position())  # B smashes crowned A: +2 -> B leads alone
	await physics_frames(2)
	assert_eq(s.mode.crown, b)
	# Make it a tie: A smashes B (B no longer... ) -> A 1 + (B crowned: +2) = 3 vs B 2 -> A leads.
	await physics_frames(int(5.2 * 60))
	s.mode.host_on_smash(-1, -1, false)  # no-op guard
	var scores := s.mode.scores.duplicate()
	s.mode.scores[a] = 2
	s.mode.scores[b] = 2
	s.mode.host_update_crown()
	await physics_frames(1)
	assert_eq(s.mode.crown, -1, "tie: no crown")
	s.mode.scores = scores

func test_crown_on_minimap() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	var hud := s.create_presentation(false)
	await physics_frames(10)
	await _smash_by_rocket(s, a)
	var crowns := hud.minimap.markers().filter(func(m: Dictionary) -> bool: return m["kind"] == "crown")
	assert_eq(crowns.size(), 1)
	if crowns.size() == 1:
		assert_eq(int(crowns[0]["id"]), a, "crown marker on the leader")
