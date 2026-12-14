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
	assert_eq(s.combat.hull(b).plates, s.mode.def.hull_plates, "one pistol rivet only chips (no plate yet)")
	await _press(s, a)
	assert_eq(fired.size(), 1, "pistol has a cooldown")
	var cadence := int(CombatSystem.weapon_def(CombatSystem.SIDEARM_ID).duration * 60.0) + 2
	await physics_frames(cadence)
	assert_eq(fired.size(), 2, "the press made during the cooldown fires once it ends (buffered, 0.8.7)")
	await physics_frames(cadence)
	await _press(s, a)
	assert_eq(fired.size(), 3, "fires again after the cooldown")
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
	var bm := ((real.find_child("Beam", true, false) as MeshInstance3D).mesh.surface_get_material(0)) as StandardMaterial3D
	assert_eq(bm.distance_fade_mode, BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA, "beam fades near the camera (no green screen)")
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

# ---------------------------------------------------------------- feel pass

func test_touch_stick_auto_gas_while_steering() -> void:
	var tc := TouchControls.new()
	tc.size = Vector2(1600, 900)
	add_child(tc)
	await get_tree().process_frame
	var c: Vector2 = (tc.rects["stick_zone"] as Rect2).get_center()
	var r: float = tc.rects["stick_radius"]
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.position = c
	down.pressed = true
	tc.handle_event(down)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = c + Vector2(r, 0)  # full right, no "up" at all
	tc.handle_event(drag)
	var f := InputFrame.new()
	tc.merge_into(f)
	assert_near(f.throttle, 1.0, 0.001, "steering hard keeps full gas")
	assert_gt(f.steer, 0.9)
	drag.position = c + Vector2(0, r)  # pull back
	tc.handle_event(drag)
	f = InputFrame.new()
	tc.merge_into(f)
	assert_lt(f.throttle, -0.5, "pulling back brakes / reverses")
	tc.queue_free()

func test_camera_follows_travel_not_the_drifting_nose() -> void:
	var s := CombatHarness.session(self)
	var k := CombatHarness.kart(s, Vector3(0, 0, 20), 0.0, "K")
	var cam := KartCamera.new()
	add_child(cam)
	cam.follow(s.karts[k])
	var kart: Kart = s.karts[k]
	var f := InputFrame.new()
	f.throttle = 1.0
	await CombatHarness.frames(self, s, k, f, 90)
	f.steer = 1.0
	f.drift = true
	await CombatHarness.frames(self, s, k, f, 40)
	var v := kart.get_velocity()
	var travel := atan2(-v.x, -v.z)
	var cam_yaw: float = cam._arm.rotation.y
	assert_lt(absf(angle_difference(cam_yaw, travel)), absf(angle_difference(kart.heading, travel)) + 0.05,
		"camera sits closer to the travel direction than the kart's nose")
	cam.queue_free()
	s.queue_free()

func test_yard_has_life() -> void:
	GreyboxArena.force_dressing = true
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	add_child(a)
	await get_tree().process_frame
	assert_eq(a.find_children("*HangingCargo*", "", true, false).size(), HarborLife.CRANE_X.size(), "cargo under cranes")
	assert_eq(a.find_children("*SteamVent*", "", true, false).size(), HarborLife.VENTS.size())
	assert_eq(a.find_children("*WarningBeacon*", "", true, false).size(), HarborLife.BEACONS.size())
	var ship := a.find_child("CargoShip", true, false) as Node3D
	var x0 := ship.position.x
	await get_tree().create_timer(0.3).timeout
	assert_gt(ship.position.x, x0, "the ship moves")
	assert_true(Audio.ambience_playing(), "rain + harbor ambience loop")
	for n in ["LaneLines", "CrateBays", "WallStripes"]:
		assert_true(a.find_child(n, true, false) != null, n + " painted on the yard")
	GreyboxArena.force_dressing = false
	a.queue_free()

func test_pistol_chips_three_hits_per_plate() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(0, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(3)
	var chips := [0]
	s.combat.chip_landed.connect(func(_v: int, _a: int) -> void: chips[0] += 1)
	var per_plate := CombatSystem.SIDEARM_DEF.count
	var wait := int(CombatSystem.SIDEARM_DEF.duration * 60.0) + 2
	for i in per_plate - 1:
		await _press(s, a)
		await physics_frames(wait)
	assert_eq(chips[0], per_plate - 1, "chip feedback on each rivet")
	assert_eq(s.combat.hull(b).plates, s.mode.def.hull_plates, "still full plates")
	await _press(s, a)
	assert_eq(s.combat.hull(b).plates, s.mode.def.hull_plates - 1, "the %dth rivet takes a plate" % per_plate)
	s.queue_free()

func test_how_to_play_on_first_practice_runs() -> void:
	Prefs.set_value("profile", "howto_seen", 0, false)
	var scene: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Hud = scene.get("session").hud
	assert_true(hud.how_to != null and is_instance_valid(hud.how_to), "controls card on the first run")
	assert_true(get_tree().paused, "practice waits for the player")
	(hud.how_to.find_child("Go", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_false(get_tree().paused, "Let's go resumes")
	assert_eq(int(Prefs.get_value("profile", "howto_seen")), 1)
	scene.queue_free()
	await get_tree().process_frame
	Prefs.set_value("profile", "howto_seen", 2, false)
	var again: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(again)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true((again.get("session") as MatchSession).hud.how_to == null, "not after two runs")
	again.queue_free()
	get_tree().paused = false
