extends TestCase
## Owner request (2026-12-13): crosshair + aim assist. Aim assist is host-side (lobby toggle "aim_assist",
## on by default): shots bend toward the nearest visible rival inside a small cone. The HUD crosshair
## shows where Fire goes and locks onto that rival.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5  ## facing -X

func _session(assist: bool) -> MatchSession:
	return CombatHarness.session(self, {"aim_assist": assist, "sidearm": true})

## The shooter is this device's human player (aim assist is for people, bots aim for themselves).
func _me(s: MatchSession, pos: Vector3) -> int:
	var id := s.host_add_kart(1, "Me", pos, FACE_WEST)
	CombatHarness.script_local_input(s)
	return id

func _rocket_dir(s: MatchSession) -> Vector3:
	for pid: int in s.combat.projectiles:
		var p: Projectile = s.combat.projectiles[pid]
		return Vector3(p.velocity.x, 0, p.velocity.z).normalized()
	return Vector3.ZERO

func test_rocket_bends_toward_rival_inside_cone() -> void:
	var s := _session(true)
	var a := _me(s, Vector3(20, 0, LANE_Z))
	var b := CombatHarness.kart(s, Vector3(0, 0, LANE_Z - 3), FACE_WEST, "B")  # ~8.5° off A's nose
	await physics_frames(3)
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	var d := _rocket_dir(s)
	var to_b := (Vector3(0, 0, LANE_Z - 3) - Vector3(20, 0, LANE_Z)).normalized()
	assert_lt(rad_to_deg(d.angle_to(to_b)), 2.0, "rocket heads for the rival (%s)" % d)
	s.queue_free()

func test_no_bend_when_off_or_outside_cone() -> void:
	var s := _session(false)
	var a := _me(s, Vector3(20, 0, LANE_Z))
	CombatHarness.kart(s, Vector3(0, 0, LANE_Z - 3), FACE_WEST, "B")
	await physics_frames(3)
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	assert_lt(rad_to_deg(_rocket_dir(s).angle_to(Vector3.LEFT)), 1.0, "assist off: straight ahead")
	s.queue_free()
	var s2 := _session(true)
	var a2 := _me(s2, Vector3(20, 0, LANE_Z))
	CombatHarness.kart(s2, Vector3(5, 0, LANE_Z - 12), FACE_WEST, "Wide")  # ~39° off
	await physics_frames(3)
	CombatHarness.give(s2, a2, &"flare_rocket")
	await CombatHarness.fire(self, s2, a2)
	assert_lt(rad_to_deg(_rocket_dir(s2).angle_to(Vector3.LEFT)), 1.0, "outside the cone: straight ahead")
	s2.queue_free()

func test_assist_makes_an_off_axis_pistol_shot_land() -> void:
	var s := _session(true)
	var a := _me(s, Vector3(20, 0, LANE_Z))
	var b := CombatHarness.kart(s, Vector3(4, 0, LANE_Z - 2.6), FACE_WEST, "B")  # ~9° off, outside the 7° pistol cone
	await physics_frames(3)
	var chips := [0]
	s.combat.chip_landed.connect(func(_v: int, _a: int) -> void: chips[0] += 1)
	await CombatHarness.fire(self, s, a)
	assert_eq(chips[0], 1, "assisted rivet lands")
	assert_true(b >= 0)
	s.queue_free()

func test_bots_get_no_assist() -> void:
	var s := _session(true)
	var bot := CombatHarness.kart(s, Vector3(20, 0, LANE_Z), FACE_WEST, "Bot")
	CombatHarness.kart(s, Vector3(0, 0, LANE_Z - 3), FACE_WEST, "B")
	await physics_frames(3)
	assert_eq(s.combat.assist_target(bot), -1, "bots aim on their own")
	s.queue_free()

func test_assist_is_a_lobby_option_on_by_default() -> void:
	assert_true(bool(Net.DEFAULT_SETTINGS.get("aim_assist", false)))
	var off := CombatHarness.session(self)
	assert_false(off.mode.def.aim_assist, "absent setting = off")
	off.queue_free()

func test_crosshair_locks_on() -> void:
	var s := _session(true)
	var me := s.host_add_kart(1, "Me", Vector3(20, 0, LANE_Z), FACE_WEST)
	var b := CombatHarness.kart(s, Vector3(0, 0, LANE_Z - 3), FACE_WEST, "B")
	var hud := s.create_presentation(false)
	await physics_frames(3)
	var ch: Crosshair = hud.crosshair
	assert_true(ch != null and ch.visible, "crosshair on by default")
	assert_eq(ch.lock_target(), b, "locks onto the rival in the assist cone")
	Prefs.set_value("access", "crosshair", false, false)
	await get_tree().process_frame
	assert_false(ch.visible, "can be switched off (Accessibility)")
	Prefs.set_value("access", "crosshair", true, false)
	assert_true(me >= 0)
	s.queue_free()

## Hit marker (0.9.2): the crosshair confirms your hits: a small mark for a pistol chip, a bigger
## orange one when a plate breaks. Someone else's hit shows nothing.
func test_crosshair_hit_marker() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var me := s.host_add_kart(1, "Me", Vector3(10, 0, 34), PI * 0.5)
	var b := CombatHarness.kart(s, Vector3(0, 0, 34), PI * 0.5, "B")
	var c := CombatHarness.kart(s, Vector3(-10, 0, 34), PI * 0.5, "C")
	var hud := s.create_presentation(true)
	await physics_frames(3)
	var ch := hud.find_child("Crosshair", true, false) as Crosshair
	assert_true(ch != null, "HUD has the crosshair")
	s.combat.try_hit(b, c, s.karts[c].get_kart_position())
	assert_eq(ch.marker_left, 0.0, "not my hit: no marker")
	s.combat.try_hit(b, me, s.karts[me].get_kart_position())
	assert_gt(ch.marker_left, 0.0, "my hit: marker")
	assert_true(ch.marker_big, "a plate broke: big marker")
	s.queue_free()
