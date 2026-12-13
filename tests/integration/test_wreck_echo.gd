extends TestCase
## M4-05: after a smash the victim drives a ghost for the 3 s wait; touching the killer steals
## exactly 1 point, once per death.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func test_ghost_steals_exactly_one_point_once() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var killer := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "Killer")
	var victim := CombatHarness.kart(s, Vector3(2, 0, LANE_Z), -FACE_WEST, "Victim")  # 8 m away, faces the killer
	await physics_frames(10)
	CombatHarness.give(s, killer, &"flare_rocket")
	await CombatHarness.fire(self, s, killer)
	await physics_frames(15)
	assert_true(s.karts[victim].ghost, "victim is a ghost")
	assert_eq(int(s.mode.scores[killer]), 1)
	var steals := CombatHarness.count_events(s, "ghost_steal")
	# The ghost drives (InputFrames) into the killer, and keeps pushing against it.
	await CombatHarness.frames(self, s, victim, InputFrame.make(1.0), 160)  # the whole 3 s ghost window
	assert_eq(steals.size(), 1, "exactly one steal")
	assert_eq(int(s.mode.scores[killer]), 0, "killer lost a point")
	assert_eq(int(s.mode.scores[victim]), 1, "ghost gained it")

func test_ghost_cannot_be_hit_or_pick_crates() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	await physics_frames(30)
	assert_true(s.karts[b].ghost)
	assert_false(s.combat.try_hit(b, a, Vector3(10, 0, LANE_Z)), "ghosts can't be hit")
	assert_false(s.combat.live_karts().has(b), "ghosts are not live (no crates, no rams)")

func test_world_smash_ghost_has_nothing_to_steal() -> void:
	var s := CombatHarness.session(self)
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(5)
	s.combat.smash(a, -1)  # crushed by the world (Crane Drop)
	await physics_frames(2)
	assert_false(s.combat.hull(a).steal_ready)
