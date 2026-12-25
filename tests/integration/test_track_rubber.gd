extends TestCase
## 1.0.11: circuits look raced on: black brake streaks laid before every tight bend, ONE ribbon mesh per
## circuit (unshaded, no lights, no shadows). The darker rubbered-in racing line down the middle was
## already in the road shader (race_road.gdshader "rubber"). 2.15: black laid over the road by the vertex
## colour's alpha instead of a multiply (graphics brief, effect 5): the same darkening, and it fades in fog.

const TIGHT := 20.0  ## m: bends tighter than this get brake marks (as the tyre walls)

func test_every_circuit_has_brake_marks_before_its_tight_bends() -> void:
	for f: String in DirAccess.get_files_at("res://data/tracks"):
		if not f.ends_with(".tres"):
			continue
		var t := RaceTrack.new()
		t.track_def = load("res://data/tracks/" + f)
		add_child(t)
		await get_tree().process_frame
		for n in ["BrakeMarks"]:
			var mi := t.find_child(n, true, false) as MeshInstance3D
			assert_true(mi != null, "%s: %s" % [f, n])
			var mat := mi.material_override as StandardMaterial3D
			assert_true(mat != null and mat.blend_mode == BaseMaterial3D.BLEND_MODE_MIX and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA \
				and mat.vertex_color_use_as_albedo and mat.albedo_color.get_luminance() < 0.001, "%s: %s lays black over the road" % [f, n])
			var darkest := 0.0
			for c: Color in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
				assert_lt(c.get_luminance(), 0.001, "%s: %s: black" % [f, n])
				darkest = maxf(darkest, c.a)
			assert_gt(darkest, 0.15, "%s: %s darkens the road" % [f, n])
			assert_lt(darkest, 0.6, "%s: %s doesn't paint it black" % [f, n])
			assert_eq(mi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			assert_eq(mi.mesh.get_surface_count(), 1, "one draw")
			var half := t.track_def.road_width * 0.5
			for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var q := Vector3(v.x, 0, v.z)
				var c := t.path.positions[t.path.closest(q)]
				assert_lt(c.distance_to(q), half + 0.01, "%s: %s stays on the road" % [f, n])
				break  # one sample per mesh keeps the test quick; the builder clamps every vertex
		var marks := t.find_child("BrakeMarks", true, false) as MeshInstance3D
		var bends := t.tight_bend_starts(TIGHT)
		assert_gt(float(bends.size()), 0.0, "%s has tight bends" % f)
		var verts: PackedVector3Array = marks.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for s: float in bends:
			var before := t.path.pos_at(s - 15.0)
			var near := false
			for v in verts:
				if Vector2(v.x - before.x, v.z - before.z).length() < 6.0:
					near = true
					break
			assert_true(near, "%s: streaks before the bend at %.0f m" % [f, s])
		t.queue_free()
		await get_tree().process_frame
