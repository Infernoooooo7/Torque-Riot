extends TestCase
## Free Ride (2.2) builds the next world on another thread while you drive (RedlineTrack.assemble).

func after_each() -> void:
	GreyboxArena.force_dressing = false

func _count(n: Node) -> int:
	var c := 1
	for k in n.get_children(true):
		c += _count(k)
	return c

func test_a_track_built_out_of_the_scene_is_the_same_track() -> void:
	GreyboxArena.force_dressing = true
	for id: String in ["neon_bay", "red_mesa", "crown_city"]:
		var there := RedlineTrack.new()
		there.track_def = Redline.track(id)
		if DisplayServer.get_name() == "headless":  # its renderer keeps its lists without locks; tools/redline/thread_soak.tscn does it for real
			there.assemble()
		else:
			var job := Thread.new()
			job.start(there.assemble)
			while job.is_alive():
				await get_tree().process_frame
			job.wait_to_finish()
		var t0 := Time.get_ticks_usec()
		add_child(there)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		assert_lt(ms, 400.0, "%s: walking in takes no build" % id)
		var here := RedlineTrack.new()
		here.track_def = Redline.track(id)
		add_child(here)
		assert_eq(_count(there), _count(here), "%s: the same things stand in it" % id)
		print("BUILD %s thread %.0f ms, in place %.0f ms, going live %.0f ms, %d nodes" % [id, there.build_ms, here.build_ms, ms, _count(here)])
		await get_tree().physics_frame
		var q := PhysicsRayQueryParameters3D.create(there.path.positions[40] + Vector3.UP * 3.0, there.path.positions[40] - Vector3.UP * 3.0)
		assert_false(there.get_world_3d().direct_space_state.intersect_ray(q).is_empty(), "%s: the road carries" % id)
		there.free()
		here.free()
