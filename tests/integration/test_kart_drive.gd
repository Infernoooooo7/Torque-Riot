extends TestCase
## M1-03/04/05: acceleration, steering, reverse — driven only by InputFrames.

var world: Node3D
var kart: Kart

func before_each() -> void:
	world = DriveHarness.flat_world(self, 12)  # 96 x 96 m
	kart = DriveHarness.spawn(world, Vector3(0, 0, 40))
	await DriveHarness.settle(self, kart)

func test_reaches_90_percent_within_time_to_90() -> void:
	var t := kart.tuning
	var ticks := 0
	var limit := int(ceil(t.time_to_90 * 60.0))
	while kart.get_speed() < 0.9 * t.max_speed and ticks < limit:
		await DriveHarness.drive(self, kart, InputFrame.make(1.0), 1)
		ticks += 1
	assert_true(kart.get_speed() >= 0.9 * t.max_speed,
		"speed %.2f after %d ticks (limit %d)" % [kart.get_speed(), ticks, limit])
	assert_true(t.time_to_90 <= 3.0)

func test_never_exceeds_max_speed_without_boost() -> void:
	var top := 0.0
	for i in 150:
		await DriveHarness.drive(self, kart, InputFrame.make(1.0), 1)
		top = maxf(top, kart.get_speed())
	assert_lt(top, kart.tuning.max_speed + 0.05)

func test_no_input_does_not_move() -> void:
	var p0 := kart.get_kart_position()
	await DriveHarness.drive(self, kart, InputFrame.new(), 120)
	assert_lt(p0.distance_to(kart.get_kart_position()), 0.05)

func test_steer_right_turns_clockwise() -> void:
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 40)
	var h0 := kart.get_heading()
	await DriveHarness.drive(self, kart, InputFrame.make(1.0, 1.0), 30)
	# Clockwise seen from above = heading decreases (yaw is counter-clockwise positive).
	assert_lt(angle_difference(h0, kart.get_heading()), -0.3)

func test_steer_left_turns_counter_clockwise() -> void:
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 40)
	var h0 := kart.get_heading()
	await DriveHarness.drive(self, kart, InputFrame.make(1.0, -1.0), 30)
	assert_gt(angle_difference(h0, kart.get_heading()), 0.3)

func test_zero_steer_keeps_heading() -> void:
	var h0 := kart.get_heading()
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 180)
	assert_lt(absf(rad_to_deg(angle_difference(h0, kart.get_heading()))), 2.0)

func test_steer_at_standstill_does_not_spin() -> void:
	var h0 := kart.get_heading()
	await DriveHarness.drive(self, kart, InputFrame.make(0.0, 1.0), 60)
	assert_lt(absf(rad_to_deg(angle_difference(h0, kart.get_heading()))), 1.0)

func test_reverse_moves_backwards_capped() -> void:
	kart.queue_free()
	kart = DriveHarness.spawn(world, Vector3(10, 0, -40))  # backing towards +Z: 80 m of room
	await DriveHarness.settle(self, kart)
	var p0 := kart.get_kart_position()
	var lowest := 0.0
	for i in 180:
		await DriveHarness.drive(self, kart, InputFrame.make(-1.0), 1)
		lowest = minf(lowest, kart.get_speed())
	assert_lt(kart.get_speed(), -1.0, "moving backwards")
	assert_gt(lowest, -kart.tuning.reverse_speed - 0.05, "capped at reverse_speed")
	var moved := kart.get_kart_position() - p0
	assert_gt(moved.dot(-kart.forward_dir()), 3.0, "moved opposite to heading")

func test_brake_stops_forward_motion() -> void:
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 90)
	await DriveHarness.drive(self, kart, InputFrame.make(-1.0), 60)
	assert_lt(kart.get_speed(), 1.0)
