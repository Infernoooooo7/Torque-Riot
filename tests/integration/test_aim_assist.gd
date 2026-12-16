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

# ------------------------------------------------------------------ better aim assist (2026-12-16)
## Owner (2026-12-16, on a phone with touch controls): "improve aim assist". Thumbs steer loosely, so
## the assist now (host-side, no RNG): locks the rival nearest your crosshair line inside a wider,
## weighted cone (not just the nearest car); holds that lock for a moment instead of flicking between
## cars; leads moving cars by the shot's real flight time; never locks through walls; and never helps
## a forward shot hit anything beside or behind you (only rear fire looks back).

const ME := Vector3(20, 0, LANE_Z)

## A spot `dist` m from ME, `deg` degrees off its nose (west); side -1 = toward -Z, +1 = toward +Z.
func _off_nose(deg: float, dist: float, side: float = -1.0) -> Vector3:
	var r := deg_to_rad(deg)
	return ME + Vector3(-cos(r), 0.0, side * sin(r)) * dist

## Flat direction from the shooter's muzzle to where a kart is now.
func _dir_to(s: MatchSession, from_id: int, to_id: int) -> Vector3:
	var k: Kart = s.karts[from_id]
	var from := k.get_kart_position() + k.forward_dir() * BaseWeapon.MUZZLE_FORWARD
	var d := (s.karts[to_id] as Kart).get_kart_position() - from
	return Vector3(d.x, 0.0, d.z).normalized()

## Degrees between the shooter's nose and a rival (as the assist measures it).
func _off_deg(s: MatchSession, from_id: int, to_id: int) -> float:
	var k: Kart = s.karts[from_id]
	var d := (s.karts[to_id] as Kart).get_kart_position() - k.get_kart_position()
	return rad_to_deg(Vector3(d.x, 0.0, d.z).angle_to(k.forward_dir()))

func _hold_rear(s: MatchSession, kart_id: int, on: bool) -> void:
	var f := InputFrame.new()
	f.rear_modifier = on
	s.host_set_frame(kart_id, f)

func test_prefers_the_rival_on_your_line_over_the_nearest_car() -> void:
	var s := _session(true)
	var me := _me(s, ME)
	var near := CombatHarness.kart(s, _off_nose(10.0, 12.0), FACE_WEST, "Near")  # in the cone, off to the side
	var on_line := CombatHarness.kart(s, _off_nose(1.0, 32.0, 1.0), FACE_WEST, "OnLine")  # on the crosshair
	await physics_frames(3)
	assert_eq(s.combat.assist_target(me), on_line, "locks the car on your line, not the nearest (near=%d)" % near)
	CombatHarness.give(s, me, &"flare_rocket")
	await CombatHarness.fire(self, s, me)
	assert_lt(rad_to_deg(_rocket_dir(s).angle_to(_dir_to(s, me, on_line))), 2.0, "rocket heads for it")
	s.queue_free()

func test_wide_cone_catches_a_rival_a_thumb_off_the_nose() -> void:
	var s := _session(true)
	var me := _me(s, ME)
	var b := CombatHarness.kart(s, _off_nose(16.0, 20.0), FACE_WEST, "B")  # outside the old 12° cone
	await physics_frames(3)
	assert_eq(s.combat.assist_target(me), b, "16° off the nose: still locked")
	CombatHarness.give(s, me, &"flare_rocket")
	await CombatHarness.fire(self, s, me)
	assert_lt(rad_to_deg(_rocket_dir(s).angle_to(_dir_to(s, me, b))), 2.0, "rocket bends to it")
	s.queue_free()

func test_lock_sticks_when_another_rival_edges_nearer_your_line() -> void:
	# Control: with both there from the start, B (a little nearer the line) is the pick.
	var c := _session(true)
	var cme := _me(c, ME)
	CombatHarness.kart(c, _off_nose(4.0, 20.0), FACE_WEST, "A")
	var cb := CombatHarness.kart(c, _off_nose(2.0, 20.0, 1.0), FACE_WEST, "B")
	await physics_frames(3)
	assert_eq(c.combat.assist_target(cme), cb, "control: B scores better on its own")
	c.queue_free()
	# Locked on A first: B turning up slightly nearer the line doesn't steal it (no flicking).
	var s := _session(true)
	var me := _me(s, ME)
	var a := CombatHarness.kart(s, _off_nose(4.0, 20.0), FACE_WEST, "A")
	await physics_frames(3)
	assert_eq(s.combat.assist_target(me), a, "locked on A")
	var b := CombatHarness.kart(s, _off_nose(2.0, 20.0, 1.0), FACE_WEST, "B")
	for i in 20:
		await physics_frames(1)
		if s.combat.assist_target(me) != a:
			break
	assert_eq(s.combat.assist_target(me), a, "lock stays on A (b=%d)" % b)
	CombatHarness.give(s, me, &"flare_rocket")
	await CombatHarness.fire(self, s, me)
	assert_lt(rad_to_deg(_rocket_dir(s).angle_to(_dir_to(s, me, a))), 2.0, "the shot follows the lock")
	s.queue_free()

func test_a_rival_squarely_on_your_line_takes_the_lock() -> void:
	var s := _session(true)
	var me := _me(s, ME)
	var a := CombatHarness.kart(s, _off_nose(9.0, 30.0), FACE_WEST, "A")
	await physics_frames(3)
	assert_eq(s.combat.assist_target(me), a, "locked on A")
	var b := CombatHarness.kart(s, _off_nose(0.0, 14.0), FACE_WEST, "B")
	await physics_frames(3)
	assert_eq(s.combat.assist_target(me), b, "a car right on your line takes the lock")
	s.queue_free()

func test_lock_lingers_a_moment_after_the_rival_slips_wide_then_lets_go() -> void:
	var s := _session(true)
	var wide: Variant = s.combat.mode.get("aim_assist_wide_deg")
	var stick: Variant = s.combat.mode.get("aim_assist_stick_deg")
	var hold: Variant = s.combat.mode.get("aim_assist_stick_time")
	if wide == null or stick == null or hold == null:
		fail("ModeDef has aim_assist_wide_deg / aim_assist_stick_deg / aim_assist_stick_time")
		s.queue_free()
		return
	var me := _me(s, ME)
	var a := CombatHarness.kart(s, _off_nose(17.0, 40.0), PI, "A")  # faces +Z: backing up takes it wider
	await physics_frames(3)
	assert_eq(s.combat.assist_target(me), a, "locked")
	var back := InputFrame.new()
	back.throttle = -0.35
	s.host_set_frame(a, back)
	var hold_ticks := int(round(float(hold) * NetConstants.TICK_RATE))
	var out := -1  # ticks since A slipped out of the wide cone
	var lingered := false
	var released := false
	for i in 600:
		await physics_frames(1)
		var off := _off_deg(s, me, a)
		if off <= float(wide) + 0.3:
			assert_eq(out, -1, "A only drifts wider")
			continue
		if off >= float(stick) - 0.3:
			break
		out += 1
		if out == hold_ticks / 2:
			lingered = s.combat.assist_target(me) == a
		if out == hold_ticks + 3:
			released = s.combat.assist_target(me) == -1
			break
	assert_gt(float(out), float(hold_ticks / 2), "test geometry: A stays between the cones long enough")
	assert_true(lingered, "the lock lingers a moment after A slips out of the wide cone")
	assert_true(released, "...then lets go")
	s.queue_free()

func test_rocket_leads_a_car_turning_away_and_hits_it() -> void:
	var s := _session(true)
	var me := _me(s, ME)
	var b := CombatHarness.kart(s, Vector3(-5, 0, LANE_Z + 6), PI * 0.25, "B")  # drives off diagonally (-X, -Z)
	var reached := [0]
	s.combat.hit_landed.connect(func(v: int, _a: int, _p: int) -> void:
		if v == b:
			reached[0] += 1)
	s.combat.hit_blocked.connect(func(v: int) -> void:
		if v == b:
			reached[0] += 1)
	CombatHarness.give(s, me, &"flare_rocket")
	var gas := InputFrame.new()
	gas.throttle = 1.0
	s.host_set_frame(b, gas)
	var kb: Kart = s.karts[b]
	for i in 240:
		await physics_frames(1)
		if Vector3(kb.get_velocity().x, 0, kb.get_velocity().z).length() >= kb.tuning.max_speed * 0.97:
			break
	assert_lt(_off_deg(s, me, b), 12.0, "test geometry: B ahead in the cone at full speed")
	# Where B will be when the rocket meets it (exact intercept from the muzzle).
	var k: Kart = s.karts[me]
	var from := k.get_kart_position() + k.forward_dir() * BaseWeapon.MUZZLE_FORWARD
	var p := kb.get_kart_position() - from
	p.y = 0.0
	var v := Vector3(kb.get_velocity().x, 0, kb.get_velocity().z)
	var speed := CombatSystem.weapon_def(&"flare_rocket").speed
	var qa := v.dot(v) - speed * speed
	var qb := 2.0 * p.dot(v)
	var t := (-qb - sqrt(qb * qb - 4.0 * qa * p.dot(p))) / (2.0 * qa)
	var meet := (p + v * t).normalized()
	await CombatHarness.fire(self, s, me)
	assert_lt(rad_to_deg(_rocket_dir(s).angle_to(meet)), 1.5, "rocket aims where B will be (t=%.2f s)" % t)
	for i in 120:
		if reached[0] > 0 or s.combat.projectiles.is_empty():
			break
		await physics_frames(1)
	assert_eq(reached[0], 1, "the led rocket reaches B")
	s.queue_free()

func test_walls_break_a_lock() -> void:
	var s := _session(true)
	# Facing -Z at the container at (13, 7.8); A starts in clear view off to the left, then drives
	# behind the container (into the middle of the cone, but hidden).
	var me := s.host_add_kart(1, "Me", Vector3(13, 0, 22), 0.0)
	CombatHarness.script_local_input(s)
	var a := CombatHarness.kart(s, Vector3(6, 0, 0), -PI * 0.5, "A")  # faces +X
	await physics_frames(3)
	assert_eq(s.combat.assist_target(me), a, "in clear view: locked")
	var gas := InputFrame.new()
	gas.throttle = 0.4
	s.host_set_frame(a, gas)
	var hidden := 0
	var space := s.get_world_3d().direct_space_state
	for i in 240:
		await physics_frames(1)
		var from := (s.karts[me] as Kart).get_kart_position() + Vector3.UP * BaseWeapon.MUZZLE_HEIGHT
		var to := (s.karts[a] as Kart).get_kart_position() + Vector3.UP * BaseWeapon.MUZZLE_HEIGHT
		var blocked := not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, CombatSystem.WORLD_MASK)).is_empty()
		if not blocked:
			assert_eq(hidden, 0, "test geometry: A stays hidden once behind the container")
			continue
		hidden += 1
		assert_eq(s.combat.assist_target(me), -1, "no lock through the container")
		if _off_deg(s, me, a) < 8.0:
			break
	assert_gt(float(hidden), 0.0, "test geometry: A went behind the container")
	assert_lt(_off_deg(s, me, a), 8.0, "test geometry: hidden A right in the middle of the cone")
	CombatHarness.give(s, me, &"flare_rocket")
	await CombatHarness.fire(self, s, me)
	assert_lt(rad_to_deg(_rocket_dir(s).angle_to(Vector3.FORWARD)), 1.0, "rocket flies straight, not into the wall")
	s.queue_free()

func test_rear_fire_only_locks_behind_and_forward_never_looks_back() -> void:
	var s := _session(true)
	var me := _me(s, ME)
	var a := CombatHarness.kart(s, _off_nose(3.0, 20.0), FACE_WEST, "Ahead")
	var b := CombatHarness.kart(s, ME + Vector3(11, 0, 0.5), FACE_WEST, "Behind")
	await physics_frames(3)
	assert_eq(s.combat.assist_target(me), a, "forward: the car ahead")
	_hold_rear(s, me, true)
	await physics_frames(3)
	assert_eq(s.combat.assist_target(me, true), b, "rear held: the car behind (the forward lock doesn't carry)")
	var chips: Array[int] = []
	s.combat.chip_landed.connect(func(v: int, _a: int) -> void: chips.append(v))
	await CombatHarness.fire(self, s, me, true)
	assert_eq(chips, [b] as Array[int], "rear rivet lands behind")
	s.queue_free()
	# Nobody behind: rear fire gets no help toward the car ahead, and forward never locks behind.
	var s2 := _session(true)
	var me2 := _me(s2, ME)
	var a2 := CombatHarness.kart(s2, _off_nose(3.0, 20.0), FACE_WEST, "Ahead")
	await physics_frames(3)
	assert_eq(s2.combat.assist_target(me2), a2)
	_hold_rear(s2, me2, true)
	await physics_frames(3)
	assert_eq(s2.combat.assist_target(me2, true), -1, "rear: nothing to lock")
	var shots: Array[Vector3] = []
	s2.combat.shot.connect(func(_k: int, from: Vector3, to: Vector3, _i: int) -> void: shots.append(to - from))
	await CombatHarness.fire(self, s2, me2, true)
	assert_eq(shots.size(), 1, "one rear rivet")
	if shots.size() == 1:
		assert_lt(rad_to_deg(Vector3(shots[0].x, 0, shots[0].z).angle_to(Vector3.RIGHT)), 13.0, "straight back (within the rivet's spread)")
	s2.queue_free()
	var s3 := _session(true)
	var me3 := _me(s3, ME)
	CombatHarness.kart(s3, ME + Vector3(11, 0, 0.5), FACE_WEST, "Behind")
	await physics_frames(3)
	assert_eq(s3.combat.assist_target(me3), -1, "forward never locks a car behind you")
	s3.queue_free()

func test_assist_tuning_lives_in_mode_data() -> void:
	for id: String in MatchSession.MODE_DEFS:
		var d: ModeDef = MatchSession.MODE_DEFS[id]
		var wide: Variant = d.get("aim_assist_wide_deg")
		var stick: Variant = d.get("aim_assist_stick_deg")
		var hold: Variant = d.get("aim_assist_stick_time")
		var margin: Variant = d.get("aim_assist_switch_margin")
		var weight: Variant = d.get("aim_assist_dist_weight")
		if wide == null or stick == null or hold == null or margin == null or weight == null:
			fail("%s: ModeDef carries the aim-assist tuning" % id)
			continue
		assert_gt(float(wide), d.aim_assist_deg, "%s: the acquisition cone is wider than the core" % id)
		assert_true(float(stick) >= float(wide) and float(stick) < 90.0, "%s: a held lock never reaches your side" % id)
		assert_gt(float(hold), 0.0, id)
		assert_gt(float(margin), 0.0, id)
		assert_true(float(weight) >= 0.0 and float(weight) < 1.0, "%s: angle to your line counts more than distance" % id)
