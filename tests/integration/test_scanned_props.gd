extends TestCase
## Realism stage 1 (0.14.0): photo-scanned CC0 props (Poly Haven) baked to phone-sized meshes and
## placed per map on the race circuits and around the brawl yard — off the road, one draw per prop.

const MAX_PROP_TRIS := 12000

func _init() -> void:
	timeout_s = 300.0

func test_every_prop_in_the_sets_is_baked_and_light() -> void:
	var sets := ScannedProps.SETS
	assert_gt(sets.sets.size(), 9, "a prop set for the maps")
	for theme: String in sets.sets:
		for e: Dictionary in sets.sets[theme]:
			var path := "res://assets/models/%s/%s_prop.res" % [e["slug"], e["slug"]]
			assert_true(ResourceLoader.exists(path), path)
			var mesh := load(path) as ArrayMesh
			var tris := 0
			for s in mesh.get_surface_count():
				tris += mesh.surface_get_array_index_len(s) / 3
			assert_lt(tris, MAX_PROP_TRIS, "%s: %d triangles" % [e["slug"], tris])
			for dep: String in ResourceLoader.get_dependencies(path):
				assert_false(dep.contains(".gltf") or dep.contains(".bin"), "%s ships without the full scan" % e["slug"])

func test_race_tracks_get_scanned_props_off_the_road() -> void:
	GreyboxArena.force_dressing = true
	for theme: String in ["harbor", "desert", "galactic", "scrapyard"]:
		var t := RaceTrack.new()
		t.track_def = load("res://data/tracks/riot_ring.tres")
		t.theme_id = theme
		add_child(t)
		await physics_frames(1)
		var props := t.find_child("ScannedProps", false, false)
		assert_true(props != null, theme + ": scanned props")
		var count := 0
		var clear := t.track_def.road_width * 0.5 + t.track_def.runoff
		for mmi: MultiMeshInstance3D in props.find_children("*", "MultiMeshInstance3D", false, false):
			count += mmi.multimesh.instance_count
			for xf: Transform3D in (mmi.get_meta("xforms") as Array):
				var q := Vector3(xf.origin.x, 0, xf.origin.z)
				assert_gt(t.path.positions[t.path.closest(q)].distance_to(q), clear, "%s: %s off the road" % [theme, mmi.name])
		assert_gt(count, 30, "%s: %d props" % [theme, count])
		assert_lt(props.get_child_count(), 12 * 4, "%s: a draw per prop kind per map quarter" % theme)
		t.queue_free()
		await physics_frames(1)
	GreyboxArena.force_dressing = false

func test_brawl_yard_gets_props_outside_the_walls() -> void:
	GreyboxArena.force_dressing = true
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	a.theme_id = "scrapyard"
	add_child(a)
	await physics_frames(1)
	var props := a.find_child("ScannedProps", false, false)
	assert_true(props != null)
	var half := a.tiles * a.tile_size * 0.5
	for mmi: MultiMeshInstance3D in props.find_children("*", "MultiMeshInstance3D", false, false):
		for xf: Transform3D in (mmi.get_meta("xforms") as Array):
			assert_gt(maxf(absf(xf.origin.x), absf(xf.origin.z)), half, "outside the yard walls")
	a.queue_free()
	GreyboxArena.force_dressing = false
