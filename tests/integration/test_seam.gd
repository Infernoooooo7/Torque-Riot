extends TestCase
## M1-09: driving straight over many separate floor tiles (seams) stays smooth.

func test_vertical_jitter_below_threshold() -> void:
	var world := Node3D.new()
	add_child(world)
	ArenaBuilder.floor_grid(world, 3, 60, 2.0, Vector3.ZERO)  # 2 m tiles: a seam every 2 m, 120 m long
	var kart := DriveHarness.spawn(world, Vector3(0, 0, 55))
	await DriveHarness.settle(self, kart)
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 60)  # get up to speed
	var lo := INF
	var hi := -INF
	var vis_lo := INF
	var vis_hi := -INF
	for i in 180:
		await DriveHarness.drive(self, kart, InputFrame.make(1.0), 1)
		var y := kart.ball.global_position.y
		lo = minf(lo, y)
		hi = maxf(hi, y)
		var vy := kart.visual.global_position.y
		vis_lo = minf(vis_lo, vy)
		vis_hi = maxf(vis_hi, vy)
	var limit := kart.tuning.seam_jitter_max
	assert_gt(kart.get_speed(), kart.tuning.max_speed * 0.9, "at speed across seams")
	assert_lt(hi - lo, limit, "ball jitter %.4f m" % (hi - lo))
	assert_lt(vis_hi - vis_lo, limit, "visual jitter %.4f m" % (vis_hi - vis_lo))
