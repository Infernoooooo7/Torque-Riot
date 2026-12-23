extends TestCase
## Race mode R1 (0.12.0): a circuit built from a TrackDef, dressed by any map theme.

const TRACK := "res://data/tracks/riot_ring.tres"

func _init() -> void:
	timeout_s = 300.0

func _track(theme: String = "harbor") -> RaceTrack:
	var t := RaceTrack.new()
	t.track_def = load(TRACK)
	t.theme_id = theme
	add_child(t)
	return t

func test_path_is_a_closed_smooth_loop() -> void:
	var path := TrackPath.new(load(TRACK))
	assert_true(path.length > 650.0 and path.length < 850.0, "lap %.0f m" % path.length)
	assert_lt(path.pos_at(0.0).distance_to(path.pos_at(path.length)), 0.01, "closed")
	var hint := 0
	for s in range(0, int(path.length), 37):
		var p := path.pos_at(float(s))
		var found := path.closest(p, hint)
		hint = found
		assert_near(path.dist_of(found), float(s), path.def.sample_step + 0.01, "closest sample near s=%d" % s)
	assert_near(path.dir_at(0.0).length(), 1.0, 0.001)

func test_track_builds_road_barriers_and_grid() -> void:
	var t := _track()
	await physics_frames(2)
	assert_true(t.get_node_or_null("Floor") != null, "floor")
	assert_true(t.get_node_or_null("Road") != null, "road mesh")
	assert_eq(ThemeKit.bodies(t, "Wall").size(), 2, "a barrier body each side")
	var spawns := t.get_spawn_points()
	assert_eq(spawns.size(), NetConstants.MAX_KARTS, "a grid slot per kart")
	for i in spawns.size():
		var s := t.path.dist_of(t.path.closest(spawns[i]))
		var ahead := t.path.length - s if s > t.path.length * 0.5 else -s
		assert_gt(ahead, 0.0, "grid slot %d behind the start line" % i)
		var lateral := t.path.lateral(spawns[i], t.path.closest(spawns[i]))
		assert_lt(absf(lateral), t.track_def.road_width * 0.5 - 1.0, "grid slot %d on the road" % i)
		var fwd := Vector3(-sin(t.spawn_heading(i)), 0, -cos(t.spawn_heading(i)))
		assert_gt(fwd.dot(t.path.dir_at(s)), 0.95, "grid slot %d faces down the track" % i)
	assert_gt(t.get_waypoints().size(), 20, "racing line for bots")
	assert_gt(t.get_crate_points().size(), 6, "crate rows on the road")
	for c: Vector3 in t.get_crate_points():
		assert_lt(absf(t.path.lateral(c, t.path.closest(c))), t.track_def.road_width * 0.5, "crate on road")
	t.queue_free()

func test_kart_on_the_grid_drives_away_and_barriers_hold() -> void:
	var t := _track()
	await physics_frames(2)
	var kart := DriveHarness.spawn(t, t.get_spawn_points()[0], t.spawn_heading(0))
	await DriveHarness.settle(self, kart)
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 90)
	var p := kart.get_kart_position()
	var s := t.path.dist_of(t.path.closest(p))
	assert_true(s > 5.0 and s < 120.0, "drove forward along the track (s=%.1f)" % s)
	# Full throttle, no steering, for 8 s: the bend's barrier must keep the kart inside the corridor.
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 480)
	p = kart.get_kart_position()
	var lat := t.path.lateral(p, t.path.closest(p))
	assert_lt(absf(lat), t.track_def.road_width * 0.5 + t.track_def.runoff + 0.5, "kept in by barriers (lat %.1f)" % lat)
	assert_gt(p.y, -0.5, "still on the ground")
	t.queue_free()

func test_every_theme_dresses_the_track() -> void:
	GreyboxArena.force_dressing = true
	for id: String in GreyboxArena.MAPS:
		var t := _track(id)
		await physics_frames(1)
		assert_true(t.get_child_count() > 5, id + " built")
		assert_eq(t.theme.id, id)
		t.queue_free()
		await physics_frames(1)
	GreyboxArena.force_dressing = false

func test_night_venue_gets_lamps_and_the_road_is_chunked() -> void:
	var t := _track("harbor")
	await physics_frames(1)
	var chunks := t.road.get_children()
	assert_gt(chunks.size(), 8, "road in chunks (per-mesh light limit)")
	var lamps := t.find_child("LampPosts", false, false) as MultiMeshInstance3D
	assert_true(lamps != null, "night venue: lamp posts")
	assert_gt(lamps.multimesh.instance_count, 15)
	# 2.1: the road's own shader lays the lamps' light (and their reflection) where the posts stand.
	var m := t._road_mat
	assert_gt((m.get_shader_parameter("lamp_color") as Color).get_luminance(), 0.1, "the lamps light the road")
	assert_near(t.path.length / float(m.get_shader_parameter("lamp_every")), float(lamps.multimesh.instance_count), 0.01, "one pool of light a lamp")
	t.queue_free()
	var day := _track("desert")
	await physics_frames(1)
	assert_true(day.find_child("LampPosts", false, false) == null, "no lamps by day")
	assert_near((day._road_mat.get_shader_parameter("lamp_color") as Color).get_luminance(), 0.0, 0.001, "and none of their light")
	day.queue_free()

func test_a_power_cut_puts_the_road_lamps_out() -> void:
	GreyboxArena.force_dressing = true
	var t := _track("harbor")
	await physics_frames(1)
	t.set_floodlights(false)
	assert_lt(float(t._road_mat.get_shader_parameter("lamp_gain")), 0.2, "dark")
	t.set_floodlights(true)
	assert_near(float(t._road_mat.get_shader_parameter("lamp_gain")), 1.0, 0.001, "and back")
	t.queue_free()
	await physics_frames(1)
	GreyboxArena.force_dressing = false
