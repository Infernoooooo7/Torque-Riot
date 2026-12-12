extends TestCase
## M1-06/07/08: drift tiers, direction lock, boost on release, boost pads reuse the boost function.

var world: Node3D
var kart: Kart

func before_each() -> void:
	world = DriveHarness.flat_world(self, 12)
	kart = DriveHarness.spawn(world, Vector3(0, 0, 40))
	await DriveHarness.settle(self, kart)

func _to_top_speed() -> void:
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 100)

func _ticks_above_max(ticks: int) -> int:
	var n := 0
	for i in ticks:
		await DriveHarness.drive(self, kart, InputFrame.make(1.0), 1)
		if kart.get_speed() > kart.tuning.max_speed + 0.1:
			n += 1
	return n

func test_tier2_release_boosts_above_max_for_half_second() -> void:
	await _to_top_speed()
	var t := kart.tuning
	var hold := int((t.drift_tiers[1] + 0.2) * 60.0)
	await DriveHarness.drive(self, kart, InputFrame.make(1.0, 1.0, true), hold)
	assert_eq(kart.drift_tier, 2, "tier 2 charged")
	var above := await _ticks_above_max(120)
	assert_true(above >= 30, "%d ticks above max_speed (need >= 30)" % above)

func test_tiers_trigger_at_configured_times() -> void:
	await _to_top_speed()
	var times: Array[int] = []
	var tick := [0]
	kart.drift_tier_changed.connect(func(tier: int) -> void:
		if tier > 0:
			times.append(tick[0]))
	for i in int(2.6 * 60.0):
		tick[0] = i + 1
		await DriveHarness.drive(self, kart, InputFrame.make(1.0, 1.0, true), 1)
	assert_eq(times.size(), 3, str(times))
	if times.size() == 3:
		for k in 3:
			var expected := kart.tuning.drift_tiers[k] * 60.0
			assert_near(float(times[k]), expected, 2.0, "tier %d at tick %d" % [k + 1, times[k]])

func test_drift_direction_locks_to_initial_steer() -> void:
	await _to_top_speed()
	await DriveHarness.drive(self, kart, InputFrame.make(1.0, 1.0, true), 10)
	assert_eq(kart.drift_dir, 1)
	var h0 := kart.get_heading()
	await DriveHarness.drive(self, kart, InputFrame.make(1.0, -1.0, true), 30)
	assert_eq(kart.drift_dir, 1, "steering against the drift keeps its direction")
	assert_lt(angle_difference(h0, kart.get_heading()), -0.1, "still turning right (clockwise)")

func test_no_drift_below_min_speed() -> void:
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 12)
	assert_lt(kart.get_speed(), kart.tuning.drift_min_speed)
	await DriveHarness.drive(self, kart, InputFrame.make(0.3, 1.0, true), 5)
	assert_false(kart.is_drifting())

func test_no_drift_when_going_straight() -> void:
	await _to_top_speed()
	await DriveHarness.drive(self, kart, InputFrame.make(1.0, 0.0, true), 30)
	assert_false(kart.is_drifting())

func test_early_release_gives_no_boost() -> void:
	await _to_top_speed()
	await DriveHarness.drive(self, kart, InputFrame.make(1.0, 1.0, true), int(kart.tuning.drift_tiers[0] * 60.0) - 10)
	var boosts := [0]
	kart.boost_started.connect(func(_t: int) -> void: boosts[0] += 1)
	var above := await _ticks_above_max(60)
	assert_eq(boosts[0], 0)
	assert_eq(above, 0)

func test_boost_pad_uses_boost() -> void:
	var pad := BoostPad.new()
	pad.tier = 2
	pad.position = Vector3(0, 0, 33)
	world.add_child(pad)
	var started: Array[int] = []
	kart.boost_started.connect(func(t: int) -> void: started.append(t))
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 50)
	assert_eq(started, [2] as Array[int], "pad boost fired once with tier 2")
	var need := int(kart.tuning.boost_duration[1] * 60.0 * 0.9)
	var above := await _ticks_above_max(need + 30)
	assert_true(above >= need, "%d ticks above max (need >= %d, ~pad tier duration)" % [above, need])

func test_two_pads_do_not_stack_beyond_tier_cap() -> void:
	for z in [28.0, 18.0]:
		var pad := BoostPad.new()
		pad.tier = 3
		pad.position = Vector3(0, 0, z)
		world.add_child(pad)
	var top := 0.0
	for i in 150:
		await DriveHarness.drive(self, kart, InputFrame.make(1.0), 1)
		top = maxf(top, Vector2(kart.ball.linear_velocity.x, kart.ball.linear_velocity.z).length())
	assert_gt(top, kart.tuning.max_speed + 1.0, "pads boosted")
	assert_lt(top, kart.tuning.speed_cap(3) + 0.1, "never above the tier-3 cap")

func test_reversing_onto_pad_does_not_flip_to_full_speed() -> void:
	var pad := BoostPad.new()
	pad.tier = 2
	pad.position = Vector3(0, 0, 46)
	world.add_child(pad)
	var speeds: Array[float] = []
	var fired_at := [-1]
	kart.boost_started.connect(func(_t: int) -> void: fired_at[0] = speeds.size())
	for i in 120:
		await DriveHarness.drive(self, kart, InputFrame.make(-1.0), 1)
		speeds.append(kart.get_speed())
	assert_true(fired_at[0] > 0, "pad reached while reversing")
	if fired_at[0] > 0:
		var before := speeds[fired_at[0] - 1]
		var after := speeds[mini(fired_at[0], speeds.size() - 1)]
		assert_lt(before, -1.0, "was reversing")
		assert_lt(after - before, kart.tuning.boost_impulse[1] + 1.0, "one-tick change %.1f m/s" % (after - before))

func test_drift_slip_angle_bounded() -> void:
	await _to_top_speed()
	var worst := 0.0
	var min_fwd_ratio := 1.0
	for i in 150:
		await DriveHarness.drive(self, kart, InputFrame.make(1.0, 1.0, true), 1)
		var v := Vector3(kart.ball.linear_velocity.x, 0, kart.ball.linear_velocity.z)
		if i > 20 and v.length() > 1.0:
			worst = maxf(worst, rad_to_deg(v.angle_to(kart.forward_dir())))
			min_fwd_ratio = minf(min_fwd_ratio, kart.get_speed() / v.length())
	assert_true(kart.is_drifting(), "still drifting")
	assert_lt(worst, kart.tuning.drift_max_slip, "slip angle %.1f°" % worst)
	assert_gt(kart.get_speed(), kart.tuning.max_speed * 0.7, "keeps most speed along the heading")

func test_knockback_lifts_kart() -> void:
	# Knockback is a host event (SPEC §3), not driver input; apply it as the host would.
	kart.apply_knockback(Vector3(0, 8, 6), 0.5)
	var top := 0.0
	var y0 := kart.ball.global_position.y
	for i in 60:
		await DriveHarness.drive(self, kart, InputFrame.new(), 1)
		top = maxf(top, kart.ball.global_position.y - y0)
	assert_gt(top, 0.4, "rose %.2f m" % top)
	await DriveHarness.settle(self, kart, 30)
	assert_true(kart.is_grounded(), "landed again")
