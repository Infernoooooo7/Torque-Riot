extends TestCase
## 0.8.1 (owner play-test): no driving while respawning (Wreck Echo is now a lobby option, off by
## default), cars explode when destroyed, straight-line bullets, health / shield bars, shield
## pickups every 12 s, pistol magazine + reload counter.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func test_smashed_car_cannot_be_driven_until_respawn() -> void:
	var s := CombatHarness.session(self, {"wreck_echo": false, "glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-10, 0, LANE_Z), FACE_WEST, "B")
	s.create_presentation(false)
	await physics_frames(3)
	s.combat.try_hit(b, a, Vector3(-12, 0, LANE_Z))
	await physics_frames(1)
	var kb: Kart = s.karts[b]
	var p0 := kb.get_kart_position()
	await CombatHarness.frames(self, s, b, InputFrame.make(1.0), 60)
	assert_lt(kb.get_kart_position().distance_to(p0), 0.05, "a destroyed car doesn't drive")
	assert_false(kb.ghost, "no Wreck Echo ghost when the option is off")
	assert_false(kb.visual.visible, "the car itself is gone…")
	assert_true(s.find_child("*Wreck*", true, false) != null, "…a burning wreck sits where it blew up")
	await physics_frames(int(s.mode.def.respawn_time * 60.0) + 10)
	assert_false(s.combat.hull(b).smashed, "respawned")
	var p1 := kb.get_kart_position()
	await CombatHarness.frames(self, s, b, InputFrame.make(1.0), 60)
	assert_gt(kb.get_kart_position().distance_to(p1), 1.0, "drives again after the respawn")
	s.queue_free()

func test_wreck_echo_is_a_lobby_option_off_by_default() -> void:
	assert_false(bool(Net.DEFAULT_SETTINGS.get("wreck_echo", true)), "new lobbies: off")
	var legacy := CombatHarness.session(self)  # setting absent (old saves / M4 tests): still on
	assert_true(legacy.mode.def.wreck_echo)
	legacy.queue_free()

func test_destroyed_car_explodes() -> void:
	var s := CombatHarness.session(self, {"wreck_echo": false, "glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-10, 0, LANE_Z), FACE_WEST, "B")
	s.create_presentation(false)
	await physics_frames(3)
	var booms := [0]
	s.juice.car_exploded.connect(func(_id: int) -> void: booms[0] += 1)
	s.combat.try_hit(b, a, Vector3(-12, 0, LANE_Z))
	await physics_frames(1)
	assert_eq(booms[0], 1, "explosion on destruction")
	assert_eq(Audio.last_sfx in ["explosion", "lets_go"] or Audio.last_sfx.begins_with("horn"), true)
	s.queue_free()

func _me(s: MatchSession, pos: Vector3) -> int:
	var id := s.host_add_kart(1, "Me", pos, FACE_WEST)
	CombatHarness.script_local_input(s)
	return id

func test_bullets_fly_in_a_straight_line() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var a := _me(s, Vector3(20, 0, LANE_Z))
	await physics_frames(3)
	var shots: Array = []
	s.combat.shot.connect(func(id: int, from: Vector3, to: Vector3, _impact: int) -> void: shots.append([id, from, to]))
	await CombatHarness.fire(self, s, a)
	assert_eq(shots.size(), 1, "one straight shot")
	var from: Vector3 = shots[0][1]
	var to: Vector3 = shots[0][2]
	var d := (to - from)
	d.y = 0.0
	# 0.9.7: the roof turret has realistic spread (owner), so a rested first round may leave up to the
	# weapon's base spread off the nose; it still flies in a straight line.
	assert_lt(rad_to_deg(d.normalized().angle_to(Vector3.LEFT)), CombatSystem.SIDEARM_DEF.spread_base + 0.25, "straight ahead along the nose (within the rested spread)")
	assert_near(d.length(), CombatSystem.SIDEARM_DEF.range, 0.5, "out to full range when it hits nothing")
	s.queue_free()

func test_pistol_magazine_and_reload() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var a := _me(s, Vector3(20, 0, LANE_Z))
	var hud := s.create_presentation(false)
	await physics_frames(3)
	var mag := CombatSystem.SIDEARM_DEF.magazine
	var interval := int(CombatSystem.SIDEARM_DEF.duration * 60.0) + 2
	var fired := [0]
	s.event_applied.connect(func(k: String, _e: Array) -> void:
		if k == "fired": fired[0] += 1)
	for i in mag:
		await CombatHarness.fire(self, s, a)
		await physics_frames(interval)
	assert_eq(fired[0], mag, "a full magazine")
	assert_eq(s.combat.hull(a).ammo, 0)
	await get_tree().process_frame
	assert_true(hud.ammo_label.text.contains("RELOAD"), "counter shows the reload (%s)" % hud.ammo_label.text)
	await CombatHarness.fire(self, s, a)
	assert_eq(fired[0], mag, "empty: no shot while reloading")
	await physics_frames(int(CombatSystem.SIDEARM_DEF.reload_time * 60.0) + 5)
	assert_eq(s.combat.hull(a).ammo, mag, "reloaded")
	await get_tree().process_frame
	assert_eq(hud.ammo_label.text, "%d / %d" % [mag, mag])
	s.queue_free()

func test_health_bar_counts_plates_and_chips() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := _me(s, Vector3(-10, 0, LANE_Z))
	var hud := s.create_presentation(false)
	await physics_frames(3)
	assert_near(s.combat.health(b), 1.0, 0.001, "full health")
	s.combat.pistol_chip(b, a, s.tick)
	await physics_frames(1)
	var per := float(CombatSystem.SIDEARM_DEF.count * s.mode.def.hull_plates)
	assert_near(s.combat.health(b), 1.0 - 1.0 / per, 0.01, "a chip takes a sliver")
	s.combat.try_hit(b, a, Vector3(-12, 0, LANE_Z))
	await physics_frames(1)
	assert_near(s.combat.health(b), 0.5, 0.01, "a full hit takes a plate (chips cleared)")
	await get_tree().process_frame
	assert_near(hud.health_bar.value, 0.5, 0.01, "HUD bar follows")
	s.queue_free()

func test_shield_pickups_every_12s_fill_the_shield_bar() -> void:
	var s := CombatHarness.session(self)
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var me := _me(s, Vector3(-10, 0, LANE_Z))
	var hud := s.create_presentation(false)
	var interval := s.mode.def.shield_pickup_interval
	assert_near(interval, 12.0, 0.01, "owner: every 12 s")
	assert_eq(s.combat.shield_pickups.size(), 0)
	await physics_frames(int(interval * 60.0) + 5)
	assert_eq(s.combat.shield_pickups.size(), 1, "a shield pickup appears after 12 s")
	var sid: int = s.combat.shield_pickups.keys()[0]
	s.combat.host_take_shield(sid, me)  # as if driven through it
	await physics_frames(1)
	assert_near(s.combat.hull(me).shield_hp, 1.0, 0.001, "shield bar full")
	await get_tree().process_frame
	assert_near(hud.shield_bar.value, 1.0, 0.01, "HUD shield bar")
	s.combat.try_hit(me, a, Vector3(-12, 0, LANE_Z))
	await physics_frames(1)
	assert_eq(s.combat.hull(me).plates, s.mode.def.hull_plates, "the shield took the hit, not a plate")
	assert_near(s.combat.hull(me).shield_hp, 0.0, 0.001, "shield used up")
	s.queue_free()

func test_driving_through_a_shield_pickup_takes_it() -> void:
	var s := CombatHarness.session(self)
	var k := CombatHarness.kart(s, Vector3(0, 0, 20), PI, "K")  # faces +Z
	await physics_frames(2)
	s.combat.host_spawn_shield(Vector3(0, 0, 26))
	await CombatHarness.frames(self, s, k, InputFrame.make(0.6), 80)
	assert_near(s.combat.hull(k).shield_hp, 1.0, 0.001, "picked up by driving over it")
	assert_eq(s.combat.shield_pickups.size(), 0)
	s.queue_free()
