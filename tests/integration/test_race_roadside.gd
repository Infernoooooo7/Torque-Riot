extends TestCase
## Graphics brief 2, effect 1, RIOT's circuits: the same roadside things on all fourteen maps. Clear of the road, the
## grid, the crates, the stand and the scanned props; the same for all players.

const CIRCUITS := [["riot_ring", "harbor"], ["canopy_run", "jungle"], ["dune_sprint", "desert"], ["neon_hook", "neon"],
	["frost_run", "winter"], ["ember_speedway", "volcano"], ["petal_esses", "sakura"], ["scrap_alley", "scrapyard"],
	["orbit_ring", "galactic"], ["reef_run", "underwater"], ["skyline_rim", "neon_bay"], ["coast_road", "costa_alta"],
	["ice_descent", "glacier_pass"], ["bay_hook", "crown_city"]]

func _init() -> void:
	timeout_s = 600.0

func before_each() -> void:
	GreyboxArena.force_dressing = true
	GraphicsSettings.preset_name = "HIGH"
	GraphicsSettings.apply()

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func _circuit(p: Array) -> RaceTrack:
	var t := RaceTrack.new()
	t.track_def = load("res://data/tracks/%s.tres" % p[0])
	t.theme_id = p[1]
	add_child(t)
	return t

func test_every_map_has_a_roadside_and_a_clear_road() -> void:
	for p: Array in CIRCUITS:
		var t := _circuit(p)
		await get_tree().process_frame
		var r := t.roadside
		assert_true(r != null, "%s has a roadside" % p[1])
		if r == null:
			t.queue_free()
			continue
		var wall := t.track_def.road_width * 0.5 + t.track_def.runoff + RaceTrack.BARRIER_THICKNESS
		var stand: Array = []
		var g := t.find_child("Grandstand", false, false)
		if g != null:
			stand = g.get_meta("footprint", [])
		var count := 0
		var on_road := 0
		var in_the_way := 0
		var off_the_map := 0
		for n in r.nodes:
			var box := n.multimesh.mesh.get_aabb().size
			for xf: Transform3D in n.get_meta(&"xforms"):
				count += 1
				var flat := Vector3(xf.origin.x, 0.0, xf.origin.z)
				var solid := String(n.get_meta(&"what")) != "plants"
				var half := maxf(box.x, box.z) * 0.5 * xf.basis.get_scale().x
				on_road += 1 if t.path.positions[t.path.closest(flat)].distance_to(flat) < wall + (half * 0.7 if solid else 0.1) else 0
				for q: Vector3 in Array(t.get_spawn_points()) + Array(t.get_crate_points()):
					in_the_way += 1 if Vector2(q.x - flat.x, q.z - flat.z).length() < 2.0 else 0
				for q: Vector3 in stand:
					in_the_way += 1 if Vector2(q.x - flat.x, q.z - flat.z).length() < 1.5 else 0
				off_the_map += 1 if maxf(absf(flat.x), absf(flat.z)) > t.tiles * t.tile_size * 0.5 else 0
		print("  %s/%s: %d things in %d chunks, %.0f ms" % [p[0], p[1], count, r.nodes.size(), r.took_ms])
		assert_gt(count, 60, "%s: things beside the road" % p[1])
		assert_eq(on_road, 0, "%s: none on the road or in its walls" % p[1])
		assert_eq(in_the_way, 0, "%s: none on the grid, a crate or in the stand" % p[1])
		assert_eq(off_the_map, 0, "%s: none in the air beyond the ground" % p[1])
		assert_lt(r.took_ms, 500.0, "%s: quick to lay out" % p[1])
		t.queue_free()
		await get_tree().process_frame

func test_all_players_see_the_same() -> void:
	var first := 0
	for level: String in ["HIGH", "LOW"]:
		GraphicsSettings.preset_name = level
		GraphicsSettings.apply()
		var t := _circuit(["dune_sprint", "desert"])
		await get_tree().process_frame
		var all := []
		for n in t.roadside.nodes:
			all.append([String(n.name), n.get_meta(&"xforms"), n.get_meta(&"tints")])
		if level == "HIGH":
			first = all.hash()
		else:
			assert_eq(all.hash(), first, "the same layout on a weak phone")
		t.queue_free()
		await get_tree().process_frame

## A thing beside the road is only a picture: nothing to run into, so nothing that could differ between players.
func test_no_colliders_beside_the_road() -> void:
	var t := _circuit(["scrap_alley", "scrapyard"])
	await get_tree().process_frame
	for n in t.roadside.nodes:
		assert_eq(n.find_children("*", "CollisionObject3D", true, false).size(), 0)
	t.queue_free()
