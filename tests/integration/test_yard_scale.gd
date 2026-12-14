extends TestCase
## Play-test 2026-12-14 (owner): slower karts, bigger/wider maps with floor, walls, cover and
## spawns scaled together, crate respawn 12 s and more crate spots.

const OLD_YARD := 80.0
const OLD_MAX_SPEED := 22.0

func _arena() -> GreyboxArena:
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	add_child(a)
	return a

func test_yard_is_bigger_and_layout_scales_with_it() -> void:
	var a := _arena()
	var size := a.tiles * a.tile_size
	assert_gt(size, OLD_YARD * 1.2, "yard grew at least 20%")
	var k: float = a.layout_scale()
	assert_near(k, size / OLD_YARD, 0.001)
	var reach := 0.0
	for p: Vector3 in a.get_spawn_points():
		reach = maxf(reach, absf(p.z))
		assert_lt(absf(p.x), size * 0.5 - 2.0, "spawn inside walls")
	assert_gt(reach, 24.0 * 1.2, "spawn grid moved out with the yard")
	var far := 0.0
	for p: Vector3 in a.get_waypoints():
		far = maxf(far, maxf(absf(p.x), absf(p.z)))
		assert_lt(maxf(absf(p.x), absf(p.z)), size * 0.5 - 3.0, "waypoint inside walls")
	assert_gt(far, 30.0 * 1.2, "bot lap uses the bigger yard")
	var containers := a.find_children("Container*", "", true, false)
	var spread := 0.0
	for c: Node in containers:
		spread = maxf(spread, absf((c as Node3D).position.x))
	assert_gt(spread, 12.0 * 1.2, "cover spread out")
	a.queue_free()

func test_more_crate_spots_inside_the_yard() -> void:
	var a := _arena()
	var half := a.tiles * a.tile_size * 0.5
	var pts := a.get_crate_points()
	assert_true(pts.size() >= 12, "crate spots: %d" % pts.size())
	for p: Vector3 in pts:
		assert_lt(maxf(absf(p.x), absf(p.z)), half - 2.0, "crate inside walls")
	a.queue_free()

func test_crates_respawn_after_12s_in_every_mode() -> void:
	for f: String in DirAccess.get_files_at("res://data/modes"):
		if not f.ends_with(".tres"):
			continue
		var m: ModeDef = load("res://data/modes/" + f)
		if m.crates:
			assert_near(m.crate_respawn, 12.0, 0.001, f)

func test_karts_are_slower() -> void:
	var t: KartTuning = load("res://data/kart_tuning.tres")
	assert_lt(t.max_speed, OLD_MAX_SPEED * 0.9, "top speed lowered")
