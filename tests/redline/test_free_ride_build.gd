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

# ------------------------------------------------------------------ 2.2.2: nobody waits for the builder standing still
## The engine serves the builder between frames. A builder that needs FRAMES of them, and a main thread
## that stops to wait for it, is a game that stands still for good (2.2.0, entering Red Mesa).

const FRAMES := 25
const LOAD_MS := 8000  ## real time: a busy machine wakes the builder late
var _served: int = 0
var _begun: PackedStringArray = []

func _needs_frames(t: RedlineTrack) -> void:
	_begun.append(str(t.track_def.id))
	for i in FRAMES:
		var gate := Semaphore.new()
		(func() -> void:
			_served += 1
			gate.post()).call_deferred()
		gate.wait()
		if RedlineWorldAhead.given_up():
			return
	t.assembled = true

func _slow_builder() -> void:
	_served = 0
	_begun = []
	RedlineWorldAhead.assembler = _needs_frames

func _no_builder() -> void:
	await RedlineWorldAhead.settle()
	RedlineWorldAhead.assembler = Callable()

func test_a_world_that_is_not_ready_never_stops_the_game() -> void:
	_slow_builder()
	RedlineWorldAhead.build("red_mesa")
	await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	assert_true(RedlineWorldAhead.take("red_mesa") == null, "not finished: the match builds its own")
	RedlineWorldAhead.build("costa_alta")
	RedlineWorldAhead.drop()
	RedlineWorldAhead.build("crown_city")
	RedlineWorldAhead.build("sakura_heights")
	assert_lt(Time.get_ticks_msec() - t0, 50, "ms: nothing waited")
	var until := Time.get_ticks_msec() + LOAD_MS
	while not RedlineWorldAhead.ready() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	assert_eq(Array(_begun), ["red_mesa", "sakura_heights"], "only the last wish is built")
	var t := RedlineWorldAhead.take("sakura_heights")
	assert_true(t != null and t.assembled)
	if t != null:
		t.free()
	await _no_builder()

func test_the_light_holds_until_the_world_stands() -> void:
	_slow_builder()
	RedlineWorldAhead.build("red_mesa")
	await RedlineWorldAhead.finish("red_mesa")
	assert_eq(_served, FRAMES, "the game ran on while it was finished")
	assert_true(RedlineWorldAhead.ready())
	var t := RedlineWorldAhead.take("red_mesa")
	assert_true(t != null)
	if t != null:
		t.free()
	RedlineWorldAhead.build("red_mesa")
	await get_tree().process_frame
	await RedlineWorldAhead.settle()
	assert_true(RedlineWorldAhead.idle(), "left behind: gone before anything else is built")
	assert_true(RedlineWorldAhead.take("red_mesa") == null)
	await _no_builder()
