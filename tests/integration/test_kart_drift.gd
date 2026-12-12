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
	pad.position = Vector3(0, 0, 28)
	world.add_child(pad)
	var started: Array[int] = []
	kart.boost_started.connect(func(t: int) -> void: started.append(t))
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 90)
	assert_eq(started, [2] as Array[int], "pad boost fired once with tier 2")
	var above := await _ticks_above_max(10)
	assert_gt(float(above), 0.0, "pad boost lifts speed above max")

func test_boost_does_not_stack_beyond_tier_cap() -> void:
	await _to_top_speed()
	kart.apply_boost(3)
	kart.apply_boost(3)
	kart.apply_boost(3)
	var top := 0.0
	for i in 90:
		await DriveHarness.drive(self, kart, InputFrame.make(1.0), 1)
		top = maxf(top, kart.get_speed())
	assert_lt(top, kart.tuning.speed_cap(3) + 0.1)
