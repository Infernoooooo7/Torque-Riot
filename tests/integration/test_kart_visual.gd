extends TestCase
## M1-11: the visual kart aligns to the ground normal; idle karts hold on slopes.

func test_visual_aligns_to_ramp_normal() -> void:
	var world := Node3D.new()
	add_child(world)
	ArenaBuilder.floor_grid(world, 4, 4, 10.0, Vector3.ZERO)
	var angle := 20.0
	ArenaBuilder.ramp(world, Vector3(0, 0, 10), 8.0, 16.0, angle)
	var basis := Basis(Vector3.RIGHT, deg_to_rad(angle))
	var normal := basis * Vector3.UP
	var on_ramp := Vector3(0, 0, 10) + basis * Vector3(0, 0, -8.0) + normal * 0.05
	var kart := DriveHarness.spawn(world, on_ramp)
	await DriveHarness.settle(self, kart, 30)  # 0.5 s
	var p0 := kart.get_kart_position()
	await DriveHarness.settle(self, kart, 30)
	assert_true(kart.is_grounded(), "grounded on ramp")
	var up := kart.visual.global_transform.basis.y.normalized()
	var err := rad_to_deg(up.angle_to(normal))
	assert_lt(err, 5.0, "visual up %.1f deg from ramp normal" % err)
	assert_lt(p0.distance_to(kart.get_kart_position()), 0.2, "idle kart holds on the slope")

func test_lands_upright_after_ramp_jump() -> void:
	var world := Node3D.new()
	add_child(world)
	ArenaBuilder.floor_grid(world, 4, 12, 10.0, Vector3.ZERO)
	ArenaBuilder.ramp(world, Vector3(0, 0, 0), 8.0, 6.0, 25.0)
	var kart := DriveHarness.spawn(world, Vector3(0, 0, 50))
	await DriveHarness.settle(self, kart)
	var was_airborne := false
	for i in 240:
		await DriveHarness.drive(self, kart, InputFrame.make(1.0), 1)
		was_airborne = was_airborne or not kart.is_grounded()
		var p := kart.ball.global_position
		assert_false(is_nan(p.x) or is_nan(p.y) or is_nan(p.z), "no NaN")
	assert_true(was_airborne, "ramp launched the kart")
	await DriveHarness.settle(self, kart, 60)
	assert_true(kart.is_grounded(), "landed")
	assert_lt(rad_to_deg(kart.visual.global_transform.basis.y.angle_to(Vector3.UP)), 5.0, "upright after landing")
