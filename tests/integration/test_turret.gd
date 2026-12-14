extends TestCase
## 0.9.7 (owner): the gun is a visible turret mounted on the roof that aims and recoils, with realistic
## shooting: muzzle flash, recoil, spread that blooms under sustained fire and recovers, tracers,
## impacts, reloads. LAN-synced through the existing fired/shot events; the hitbox is unchanged.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func test_every_car_has_a_roof_turret_without_collision() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	s.create_presentation(false)
	await physics_frames(2)
	var k := s.karts[a] as Kart
	var turret := k.find_child("Turret", true, false) as Turret
	assert_true(turret != null, "roof turret on the car")
	assert_eq(turret.find_children("*", "CollisionShape3D", true, false).size(), 0, "visual only: no collision")
	assert_eq(turret.find_children("*", "CollisionObject3D", true, false).size(), 0, "no bodies either")
	assert_gt(turret.global_position.y, k.get_kart_position().y + 0.5, "mounted on the roof")
	s.queue_free()

func test_spread_blooms_under_sustained_fire_and_recovers() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(2)
	assert_near(s.combat.spread_deg(a), CombatSystem.SIDEARM_DEF.spread_base, 0.01, "rested: base spread")
	var hold := InputFrame.new()
	hold.fire = true
	await CombatHarness.frames(self, s, a, hold, 60)
	var hot := s.combat.spread_deg(a)
	assert_gt(hot, CombatSystem.SIDEARM_DEF.spread_base * 2.0, "sustained fire blooms the spread (%.1f°)" % hot)
	await CombatHarness.frames(self, s, a, InputFrame.new(), 90)
	assert_near(s.combat.spread_deg(a), CombatSystem.SIDEARM_DEF.spread_base, 0.01, "recovers after a pause")
	s.queue_free()

## Far target: careful single shots land, a long spray at the same target scatters and misses some.
func test_spray_at_range_misses_more_than_aimed_shots() -> void:
	var hits := {}
	for mode in ["aimed", "spray"]:
		var s := CombatHarness.session(self, {"sidearm": true, "seed": 9})
		var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
		var b := CombatHarness.kart(s, Vector3(-10, 0, LANE_Z), FACE_WEST, "B")  # 20 m ahead
		await physics_frames(3)
		var shots: Array = []
		s.event_applied.connect(func(k: String, ev: Array) -> void:
			if k == "shot" and int(ev[0]) == a: shots.append(int(ev[3]) if ev.size() > 3 else -1))
		s.combat.hull(b).shield_left = 999.0  # keep the target alive and in place
		if mode == "aimed":
			for i in 8:
				await CombatHarness.fire(self, s, a)
				await physics_frames(60)  # let the spread settle
		else:
			var hold := InputFrame.new()
			hold.fire = true
			await CombatHarness.frames(self, s, a, hold, 160)
		hits[mode] = float(shots.count(Turret.IMPACT_KART)) / maxf(1.0, shots.size())
		s.queue_free()
		await get_tree().process_frame
	assert_gt(float(hits["aimed"]), 0.85, "aimed shots at 20 m land (%s)" % str(hits))
	assert_lt(float(hits["spray"]), float(hits["aimed"]) - 0.15, "a long spray scatters (%s)" % str(hits))

func test_firing_recoils_and_flashes_and_the_turret_aims_at_the_shot() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	CombatHarness.kart(s, Vector3(-2, 0, LANE_Z + 6), FACE_WEST, "B")  # ahead and to the right
	s.create_presentation(false)
	await physics_frames(3)
	var turret := s.karts[a].find_child("Turret", true, false) as Turret
	await CombatHarness.fire(self, s, a)
	await get_tree().process_frame
	assert_gt(turret.recoil, 0.0, "barrel kicked back")
	assert_true(turret.flash_visible(), "muzzle flash")
	await physics_frames(20)
	var aim_dir := -turret.yaw_node().global_transform.basis.z
	var shot_dir := (turret.last_target - turret.global_position)
	shot_dir.y = 0
	assert_gt(Vector2(aim_dir.x, aim_dir.z).normalized().dot(Vector2(shot_dir.x, shot_dir.z).normalized()), 0.95, "turret swung toward its shot")
	s.queue_free()

func test_turret_dips_while_reloading() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	s.create_presentation(false)
	await physics_frames(2)
	var turret := s.karts[a].find_child("Turret", true, false) as Turret
	var hold := InputFrame.new()
	hold.fire = true
	await CombatHarness.frames(self, s, a, hold, int(CombatSystem.SIDEARM_DEF.duration * 60.0 * CombatSystem.SIDEARM_DEF.magazine) + 10)
	await get_tree().process_frame
	assert_true(s.combat.hull(a).reload_left > 0.0, "magazine empty: reloading")
	assert_true(turret.reloading, "turret shows the reload")
	s.queue_free()

# ---------------------------------------------------------------- turret polish (0.11.3)

func test_turret_has_its_own_gunshot_and_kicks_my_camera() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var me := s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), FACE_WEST)
	s.create_presentation(false)
	CombatHarness.script_local_input(s)
	await physics_frames(3)
	var juice := s.find_child("Juice", true, false) as Juice
	Audio.last_sfx = ""
	await CombatHarness.fire(self, s, me)
	assert_eq(Audio.last_sfx, "turret_shot", "turret gunshot, not the generic fire sound")
	assert_gt(juice.kick, 0.0, "my own shot kicks the camera a little")
	s.queue_free()

func test_wall_hits_leave_bullet_holes() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var me := s.host_add_kart(1, "Me", Vector3(30, 0, LANE_Z), -FACE_WEST)  # facing the east wall, 10 m away
	s.create_presentation(false)
	CombatHarness.script_local_input(s)
	await physics_frames(3)
	var juice := s.find_child("Juice", true, false) as Juice
	await CombatHarness.fire(self, s, me)
	await get_tree().process_frame
	assert_gt(float(juice.hole_count), 0.0, "a bullet hole where the round hit the wall")
	assert_true(s.find_child("BulletHoles", true, false) != null, "drawn in one MultiMesh")
	s.queue_free()

func test_crosshair_shows_reload_progress() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var me := s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), FACE_WEST)
	var hud := s.create_presentation(true)
	CombatHarness.script_local_input(s)
	await physics_frames(2)
	var ch := hud.find_child("Crosshair", true, false) as Crosshair
	var hold := InputFrame.new()
	hold.fire = true
	await CombatHarness.frames(self, s, me, hold, int(CombatSystem.SIDEARM_DEF.duration * 60.0 * CombatSystem.SIDEARM_DEF.magazine) + 10)
	await CombatHarness.frames(self, s, me, InputFrame.new(), 20)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_gt(ch.reload_fraction, 0.0, "reload ring filling")
	assert_lt(ch.reload_fraction, 1.0, "not done yet")
	s.queue_free()
