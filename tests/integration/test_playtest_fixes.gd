extends TestCase
## Owner play-test of 0.6.3 (2026-12-13): "fire button doesn't do anything", "crates give nothing",
## "some crates kill me". Fire always shoots (scrap pistol when empty-handed), real crates are easy
## to find and tell apart from bait, bots don't litter bait, pickups are announced, and the Fire
## button shows what it will fire.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func _press(s: MatchSession, id: int) -> void:
	await CombatHarness.fire(self, s, id)

func test_empty_handed_fire_shoots_the_scrap_pistol() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(0, 0, LANE_Z), FACE_WEST, "B")  # 10 m ahead of A
	await physics_frames(3)
	var fired: Array = []
	s.event_applied.connect(func(k: String, ev: Array) -> void:
		if k == "fired" and int(ev[0]) == a: fired.append(StringName(ev[1])))
	assert_eq(s.combat.hull(a).weapon, &"", "no crate weapon")
	await _press(s, a)
	assert_eq(fired, [CombatSystem.SIDEARM_ID], "Fire with no weapon shoots the scrap pistol")
	assert_eq(s.combat.hull(b).plates, s.mode.def.hull_plates - 1, "the pistol hits the rival ahead")
	await _press(s, a)
	assert_eq(fired.size(), 1, "pistol has a cooldown")
	await physics_frames(int(CombatSystem.weapon_def(CombatSystem.SIDEARM_ID).duration * 60.0) + 2)
	await _press(s, a)
	assert_eq(fired.size(), 2, "fires again after the cooldown")
	s.queue_free()

func test_pistol_is_not_a_crate_weapon() -> void:
	assert_false(CombatSystem.WEAPON_DEFS.has(CombatSystem.SIDEARM_ID), "not in the crate pool")
	assert_true(CombatSystem.weapon_def(CombatSystem.SIDEARM_ID) != null, "but every peer can look it up")

func test_no_pistol_in_tick_tock() -> void:
	var s := CombatHarness.session(self, {"mode": "tick_tock", "sidearm": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	CombatHarness.kart(s, Vector3(0, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(3)
	var fired := [0]
	s.event_applied.connect(func(k: String, _ev: Array) -> void:
		if k == "fired": fired[0] += 1)
	await _press(s, a)
	assert_eq(fired[0], 0, "Tick Tock stays pure hot potato")
	s.queue_free()

func test_real_crates_have_a_beam_bait_does_not() -> void:
	var s := CombatHarness.session(self)
	var real: Node3D = s.combat.crates.values()[0]["node"]
	assert_true(real.find_child("Beam", true, false) != null, "real crate: green light beam")
	var bait: Node3D = s.combat._make_crate_visual(Vector3.ZERO, true)
	assert_true(bait.find_child("Beam", true, false) == null, "bait: no beam (the tell)")
	s.queue_free()

func test_bots_keep_bait_until_chased() -> void:
	var s := CombatHarness.session(self)
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	CombatHarness.kart(s, Vector3(-30, 0, LANE_Z), FACE_WEST, "Far")
	await physics_frames(3)
	CombatHarness.give(s, a, &"bait_crate")
	var bot := s._make_bot(a, 0)
	bot.level = 2
	var f := bot.think(s.karts[a], s.tick)
	assert_false(f.fire, "nobody chasing: keep the bait")
	s.queue_free()

func test_pickup_popup_and_fire_button_label() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var me := s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), FACE_WEST)
	var hud := s.create_presentation(true)
	await physics_frames(2)
	await get_tree().process_frame
	assert_true(hud.touch.fire_label.to_lower().contains("pistol"), "empty-handed: button says pistol (%s)" % hud.touch.fire_label)
	s.emit_event("crate_taken", [-1, me, &"flare_rocket"])
	await get_tree().process_frame
	assert_true(hud.popup.visible and hud.popup.text.contains("FLARE ROCKET"), "pickup popup (%s)" % hud.popup.text)
	assert_eq(hud.touch.fire_label, "Flare Rocket", "button shows the crate weapon")
	s.queue_free()

func test_pistol_is_a_lobby_option_on_by_default() -> void:
	assert_true(bool(Net.DEFAULT_SETTINGS.get("sidearm", false)), "new lobbies start with the pistol on")
	var off := CombatHarness.session(self)  # setting absent: old rule, no weapon = no fire
	assert_false(off.mode.def.sidearm)
	off.queue_free()
