extends TestCase
## M3-12: each smash adds a kill-feed line; the attacker sees "SMASHED <name>!".

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func test_kill_feed_and_popup() -> void:
	PlayerStats.add("smashes")  # on a fresh profile "First Blood" would pop up over the smash
	var s := CombatHarness.session(self, {"glass_hull": true})
	var me := s.host_add_kart(1, "Pavan", Vector3(10, 0, LANE_Z), FACE_WEST)
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "Rusty")
	assert_eq(s.local_kart_id, me, "kart owned by this peer is the local kart")
	var hud := s.create_presentation(false)
	CombatHarness.script_local_input(s)
	await physics_frames(5)
	# My kart fires a rocket through InputFrames (Glass Hull: one hit smashes).
	CombatHarness.give(s, me, &"flare_rocket")
	await CombatHarness.fire(self, s, me)
	await physics_frames(40)
	assert_eq(hud.kill_feed_lines(), PackedStringArray(["Pavan smashed Rusty"]))
	assert_true(hud.popup.visible, "popup shown")
	assert_eq(hud.popup.text, "SMASHED RUSTY!")

func test_feed_trims_to_size() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var me := s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), FACE_WEST)
	var hud := s.create_presentation(false)
	var others: Array[int] = []
	for i in 7:
		others.append(CombatHarness.kart(s, Vector3(-30 + i * 5, 0, LANE_Z - 6), FACE_WEST, "B%d" % i))
	await physics_frames(5)
	for o in others:
		s.combat.try_hit(o, me, Vector3(10, 0, LANE_Z))
	await physics_frames(2)
	assert_eq(hud.kill_feed_lines().size(), s.mode.def.kill_feed_size)

func test_results_screen_on_round_end() -> void:
	var s := CombatHarness.session(self, {"round_time": 1.0})
	s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), FACE_WEST)
	CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	var hud := s.create_presentation(false)
	await physics_frames(80)
	assert_true(hud.results != null, "results screen shown")
	if hud.results != null:
		assert_true(hud.results.find_child("Podium", true, false) != null, "podium")
		assert_true(hud.results.find_child("Rematch", true, false) != null, "rematch button")
