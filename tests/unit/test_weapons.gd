extends TestCase
## M3-02..07: each weapon's forward and rear use (Flip-Fire) spawns the right thing, fired through
## InputFrames. Test lane: z = 34, A at x = 10 facing -X (heading PI/2).

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

var s: MatchSession
var a: int

func before_each() -> void:
	s = CombatHarness.session(self)
	a = CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(10)

func _target(x: float) -> int:
	return CombatHarness.kart(s, Vector3(x, 0, LANE_Z), FACE_WEST, "T")

func _plates(id: int) -> int:
	return s.combat.hull(id).plates

func _entities_of(kind: int) -> Array:
	var out: Array = []
	for e: WorldEntity in s.combat.entities.values():
		if e.kind == kind:
			out.append(e)
	return out

func _projectiles_of(kind: int) -> Array:
	var out: Array = []
	for p: Projectile in s.combat.projectiles.values():
		if p.kind == kind:
			out.append(p)
	return out

# ------------------------------------------------------------------ Rivet Spitter (M3-02)
func test_rivet_forward_hits_kart_ahead() -> void:
	var t := _target(0.0)
	CombatHarness.give(s, a, &"rivet_spitter")
	await CombatHarness.fire(self, s, a)
	assert_eq(_plates(t), 1, "kart 10 m ahead lost a plate")

func test_rivet_rear_hits_behind_not_ahead() -> void:
	var front := _target(0.0)
	var back := _target(16.0)
	CombatHarness.give(s, a, &"rivet_spitter")
	await CombatHarness.fire(self, s, a, true)
	assert_eq(_plates(back), 1, "kart 6 m behind sprayed")
	assert_eq(_plates(front), 2, "kart ahead untouched by rear spray")

# ------------------------------------------------------------------ Flare Rocket (M3-03)
func test_rocket_forward_spawns_rocket_that_hits() -> void:
	var t := _target(-10.0)
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	assert_eq(_projectiles_of(Projectile.Kind.ROCKET).size(), 1, "one rocket in flight")
	await physics_frames(40)
	assert_eq(_plates(t), 1, "rocket hit")
	assert_eq(s.combat.projectiles.size(), 0, "rocket gone")

func test_rocket_rear_drops_decoy_that_diverts_rockets() -> void:
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a, true)
	var decoys := _entities_of(WorldEntity.Kind.DECOY)
	assert_eq(decoys.size(), 1, "decoy dropped")
	if decoys.is_empty():
		return
	assert_gt((decoys[0] as WorldEntity).pos.x, 10.5, "decoy is behind the kart")
	# An enemy behind A fires at A: the rocket turns to the decoy instead.
	var enemy := CombatHarness.kart(s, Vector3(30, 0, LANE_Z), FACE_WEST, "E")
	var redirects := CombatHarness.count_events(s, "proj_redirect")
	CombatHarness.give(s, enemy, &"flare_rocket")
	await CombatHarness.fire(self, s, enemy)
	await physics_frames(40)
	assert_gt(float(redirects.size()), 0.0, "rocket redirected to the decoy")
	assert_eq(_plates(a), 2, "A not hit")

# ------------------------------------------------------------------ Mortar Pod (M3-04)
func test_mortar_forward_three_telegraphed_shells() -> void:
	var t := _target(-10.0)
	CombatHarness.give(s, a, &"mortar_pod")
	await CombatHarness.fire(self, s, a)
	var shells := _projectiles_of(Projectile.Kind.SHELL)
	assert_eq(shells.size(), 3, "3 shells")
	for p: Projectile in shells:
		assert_true(p.decal != null and is_instance_valid(p.decal), "telegraph decal at the landing spot before impact")
	await physics_frames(90)
	assert_eq(s.combat.projectiles.size(), 0, "all shells landed")
	assert_lt(float(_plates(t)), 2.0, "kart at the landing zone was hit")

func test_mortar_rear_drops_three_mines_that_trigger() -> void:
	CombatHarness.give(s, a, &"mortar_pod")
	await CombatHarness.fire(self, s, a, true)
	var mines := _entities_of(WorldEntity.Kind.MINE)
	assert_eq(mines.size(), 3, "3 mines")
	for m: WorldEntity in mines:
		assert_gt(m.pos.x, 10.5, "mine behind the kart")
	var victim := CombatHarness.kart(s, Vector3(30, 0, LANE_Z), FACE_WEST, "V")
	await physics_frames(40)  # arm
	await CombatHarness.frames(self, s, victim, InputFrame.make(1.0), 90)
	assert_lt(float(_plates(victim)), 2.0, "driving over the mines hurts")
	assert_eq(_plates(a), 2, "own mines never hurt the owner")

# ------------------------------------------------------------------ Bulwark Plate (M3-05)
func test_bulwark_forward_shield_blocks_and_ram_smashes() -> void:
	var t := _target(-6.0)
	CombatHarness.give(s, a, &"bulwark_plate")
	await CombatHarness.fire(self, s, a)
	assert_gt(s.combat.hull(a).shield_left, 4.5, "5 s shield up")
	var e := CombatHarness.kart(s, Vector3(-20, 0, LANE_Z), -FACE_WEST, "E")
	CombatHarness.give(s, e, &"rivet_spitter")
	await CombatHarness.fire(self, s, e)
	assert_eq(_plates(a), 2, "shield blocked the rivets")
	var smashes := CombatHarness.count_events(s, "smash")
	await CombatHarness.frames(self, s, a, InputFrame.make(1.0), 60)
	assert_true(s.combat.hull(t).smashed, "ramming while shielded smashes")
	assert_eq(smashes.size(), 1)
	if smashes.size() == 1:
		assert_eq(int(smashes[0][1]), a, "credited to the rammer")

func test_bulwark_rear_shield_reflects_one_projectile() -> void:
	CombatHarness.give(s, a, &"bulwark_plate")
	await CombatHarness.fire(self, s, a, true)
	assert_gt(s.combat.hull(a).rear_shield_left, 4.5, "rear shield up")
	assert_true(s.combat.hull(a).reflect_ready)
	var e := CombatHarness.kart(s, Vector3(30, 0, LANE_Z), FACE_WEST, "E")
	var reflected := CombatHarness.count_events(s, "reflected")
	CombatHarness.give(s, e, &"flare_rocket")
	await CombatHarness.fire(self, s, e)
	await physics_frames(60)
	assert_eq(reflected.size(), 1, "rocket from behind reflected")
	assert_eq(_plates(a), 2, "A unharmed")
	assert_eq(_plates(e), 1, "the reflected rocket hit its shooter")

# ------------------------------------------------------------------ Overdrive Cell (M3-06)
func test_overdrive_forward_is_tier3_boost() -> void:
	var boosts: Array[int] = []
	s.karts[a].boost_started.connect(func(tier: int) -> void: boosts.append(tier))
	CombatHarness.give(s, a, &"overdrive_cell")
	await CombatHarness.fire(self, s, a)
	assert_eq(boosts, [3] as Array[int])
	assert_gt(s.karts[a].get_speed(), s.karts[a].tuning.max_speed)

func test_overdrive_rear_is_sideways_dodge() -> void:
	await CombatHarness.frames(self, s, a, InputFrame.make(1.0), 40)
	var before: Vector3 = s.karts[a].ball.linear_velocity
	CombatHarness.give(s, a, &"overdrive_cell")
	var f := InputFrame.make(1.0, 1.0)
	f.fire = true
	f.rear_modifier = true
	await CombatHarness.frames(self, s, a, f, 1)
	await CombatHarness.frames(self, s, a, InputFrame.make(1.0), 2)
	var k: Kart = s.karts[a]
	var right := k.forward_dir().cross(Vector3.UP).normalized()
	var lateral := (k.ball.linear_velocity - before).dot(right)
	assert_gt(lateral, 5.0, "dodged right %.1f m/s" % lateral)

# ------------------------------------------------------------------ Bait Crate (M3-07)
func test_bait_forward_lobbed_ahead_explodes_on_others() -> void:
	CombatHarness.give(s, a, &"bait_crate")
	await CombatHarness.fire(self, s, a)
	var baits := _entities_of(WorldEntity.Kind.BAIT)
	assert_eq(baits.size(), 1)
	if baits.is_empty():
		return
	var b: WorldEntity = baits[0]
	assert_lt(b.pos.x, 5.0, "lobbed ahead (~10 m)")
	var v := CombatHarness.kart(s, Vector3(b.pos.x - 12.0, 0, LANE_Z), -FACE_WEST, "V")
	await physics_frames(70)
	await CombatHarness.frames(self, s, v, InputFrame.make(1.0), 80)
	assert_eq(_plates(v), 1, "bait exploded on pickup")

func test_bait_rear_dropped_behind() -> void:
	CombatHarness.give(s, a, &"bait_crate")
	await CombatHarness.fire(self, s, a, true)
	var baits := _entities_of(WorldEntity.Kind.BAIT)
	assert_eq(baits.size(), 1)
	if not baits.is_empty():
		assert_gt((baits[0] as WorldEntity).pos.x, 11.5, "behind the kart")

func test_no_weapon_no_fire() -> void:
	var fired := CombatHarness.count_events(s, "fired")
	await CombatHarness.fire(self, s, a)
	assert_eq(fired.size(), 0)

# ------------------------------------------------------------------ Slick Can (M4-01)
func test_slick_forward_oil_ahead_lowers_grip() -> void:
	CombatHarness.give(s, a, &"slick_can")
	await CombatHarness.fire(self, s, a)
	var oils := _entities_of(WorldEntity.Kind.OIL)
	assert_eq(oils.size(), 1)
	if oils.is_empty():
		return
	assert_lt((oils[0] as WorldEntity).pos.x, 0.0, "lobbed ~12 m ahead")
	var lowest := 1.0
	for i in 90:
		await CombatHarness.frames(self, s, a, InputFrame.make(1.0), 1)
		lowest = minf(lowest, s.karts[a].grip_mult)
	assert_near(lowest, s.mode.def.oil_grip_mult, 0.001, "grip cut inside the oil")
	assert_eq(s.karts[a].grip_mult, 1.0, "grip back after leaving it")

func test_slick_rear_oil_behind() -> void:
	CombatHarness.give(s, a, &"slick_can")
	await CombatHarness.fire(self, s, a, true)
	var oils := _entities_of(WorldEntity.Kind.OIL)
	assert_eq(oils.size(), 1)
	if not oils.is_empty():
		assert_gt((oils[0] as WorldEntity).pos.x, 11.0, "behind")

# ------------------------------------------------------------------ Tar Lobber (M4-02)
func test_tar_forward_slows() -> void:
	CombatHarness.give(s, a, &"tar_lobber")
	await CombatHarness.fire(self, s, a)
	var tars := _entities_of(WorldEntity.Kind.TAR)
	assert_eq(tars.size(), 1)
	var inside := 0
	var speed_after := 0.0
	for i in 120:
		await CombatHarness.frames(self, s, a, InputFrame.make(1.0), 1)
		if s.karts[a].speed_mult < 1.0:
			inside += 1
			if inside == 30:
				speed_after = s.karts[a].get_speed()
	assert_gt(float(inside), 30.0, "drove into the tar")
	assert_lt(speed_after, s.karts[a].tuning.max_speed * s.mode.def.tar_speed_mult + 1.0, "slowed to the tar cap within 0.5 s")

func test_tar_rear_behind() -> void:
	CombatHarness.give(s, a, &"tar_lobber")
	await CombatHarness.fire(self, s, a, true)
	var tars := _entities_of(WorldEntity.Kind.TAR)
	assert_eq(tars.size(), 1)
	if not tars.is_empty():
		assert_gt((tars[0] as WorldEntity).pos.x, 11.0)

# ------------------------------------------------------------------ Magnet Pulse (M4-03)
func test_magnet_forward_pulls_then_pops() -> void:
	var v := _target(-8.0)  # 4 m from the vortex placed 14 m ahead (x = -4)
	CombatHarness.give(s, a, &"magnet_pulse")
	await CombatHarness.fire(self, s, a)
	var mags := _entities_of(WorldEntity.Kind.MAGNET)
	assert_eq(mags.size(), 1)
	if mags.is_empty():
		return
	var m: WorldEntity = mags[0]
	assert_true(m.node != null and m.node.name == "MagnetRing", "telegraphed with a ring")
	var d0: float = s.karts[v].get_kart_position().distance_to(m.pos)
	await physics_frames(60)
	assert_lt(s.karts[v].get_kart_position().distance_to(m.pos), d0 - 0.5, "pulled in")
	await physics_frames(150)
	assert_eq(_entities_of(WorldEntity.Kind.MAGNET).size(), 0, "popped after 3 s")
	assert_lt(float(_plates(v)), 2.0, "pop hits karts in the middle")

func test_magnet_rear_dropped_behind() -> void:
	CombatHarness.give(s, a, &"magnet_pulse")
	await CombatHarness.fire(self, s, a, true)
	var mags := _entities_of(WorldEntity.Kind.MAGNET)
	assert_eq(mags.size(), 1)
	if not mags.is_empty():
		assert_gt((mags[0] as WorldEntity).pos.x, 11.0)

# ------------------------------------------------------------------ Tick Charge (M4-04)
func test_tick_forward_sticks_passes_on_ram_and_smashes_holder() -> void:
	var b := _target(-6.0)
	var c := CombatHarness.kart(s, Vector3(-20, 0, LANE_Z), -FACE_WEST, "C")  # faces +X towards B
	CombatHarness.give(s, a, &"tick_charge")
	await CombatHarness.fire(self, s, a)
	await physics_frames(40)
	assert_eq(s.combat.tick_holder, b, "stuck to the first kart hit")
	var passes := CombatHarness.count_events(s, "tick_pass")
	await CombatHarness.frames(self, s, c, InputFrame.make(1.0), 90)  # C rams B
	assert_gt(float(passes.size()), 0.0, "ramming passes it on")
	var holder := s.combat.tick_holder
	var smashes := CombatHarness.count_events(s, "smash")
	await CombatHarness.frames(self, s, c, InputFrame.new(), int(6.5 * 60))
	assert_eq(smashes.size(), 1, "it blew")
	if smashes.size() == 1:
		assert_eq(int(smashes[0][0]), holder, "the holder at that moment is smashed")
		assert_eq(int(smashes[0][1]), a, "credited to the thrower")

func test_tick_rear_trap_catches_rival() -> void:
	CombatHarness.give(s, a, &"tick_charge")
	await CombatHarness.fire(self, s, a, true)
	assert_eq(_entities_of(WorldEntity.Kind.TICK_TRAP).size(), 1, "trap dropped behind")
	var v := CombatHarness.kart(s, Vector3(24, 0, LANE_Z), FACE_WEST, "V")
	await physics_frames(50)
	await CombatHarness.frames(self, s, v, InputFrame.make(0.8), 90)
	assert_eq(s.combat.tick_holder, v, "rival picked it up")

# ------------------------------------------------------------------ things, not glowing balls (2.2)
func test_what_is_thrown_has_a_body() -> void:
	for made: Node3D in [Ordnance.rocket(), Ordnance.shell(), Ordnance.mine(), Ordnance.flare(), Ordnance.tick()]:
		add_child(made)
		var body := made.get_node("Body") as MeshInstance3D
		assert_gt(float(body.mesh.surface_get_array_len(0)), 100.0)
		assert_lt(body.mesh.get_aabb().size.length(), 1.6, "still the size the hit test means")
		made.queue_free()

func test_a_shell_flies_nose_first() -> void:
	CombatHarness.give(s, a, &"mortar_pod")
	await CombatHarness.fire(self, s, a)
	var shells := _projectiles_of(Projectile.Kind.SHELL)
	assert_true(shells.size() > 0, "a shell is up")
	if shells.is_empty():
		return
	var n: Node3D = (shells[0] as Projectile).node
	var was := n.global_position
	await physics_frames(4)
	if is_instance_valid(n):
		assert_gt((-n.global_basis.z).dot((n.global_position - was).normalized()), 0.9)
