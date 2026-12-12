extends TestCase
## M1-10: a bot drives the greybox arena for 60 s of physics time without falling through,
## NaNs or exceeding the boosted speed cap, and makes progress around its waypoint loop.

func test_bot_drives_60_seconds() -> void:
	var arena: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	add_child(arena)
	var kart := DriveHarness.spawn(arena, arena.get_spawn_points()[0], PI)
	var bot := BotDriver.new(arena.get_waypoints(), 5)
	await DriveHarness.settle(self, kart)
	var cap := kart.tuning.speed_cap(kart.tuning.boost_duration.size()) + 0.5
	var lowest := INF
	var fastest := 0.0
	for tick in 3600:
		kart.set_input(bot.think(kart, tick))
		await get_tree().physics_frame
		var p := kart.ball.global_position
		if is_nan(p.x) or is_nan(p.y) or is_nan(p.z):
			fail("NaN position at tick %d" % tick)
			return
		lowest = minf(lowest, kart.get_kart_position().y)
		var v := kart.ball.linear_velocity
		fastest = maxf(fastest, Vector2(v.x, v.z).length())
	assert_gt(lowest, -0.5, "never below the floor (lowest %.3f)" % lowest)
	assert_lt(fastest, cap, "top speed %.2f under boosted cap" % fastest)
	assert_true(bot.visited >= 8, "bot reached %d waypoints (needs a full lap)" % bot.visited)
