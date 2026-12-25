extends TestCase
## 1.0.1: baked ambient occlusion, worked out in code when a venue is built (LightmapGI baking is
## editor-only in Godot 4.7 and the venues are generated, so stage 6's lightmaps wait for the laptop).
## Soft dark strips where walls and barriers meet the ground, barrier faces darker towards their foot,
## contact patches under tyre-wall stacks. All on the Mobile renderer: unshaded, no lights. (2.15: black laid over
## the ground, as strong as the vertex alpha, instead of a multiply, which stayed black in fog.)

func _strip_ok(mi: MeshInstance3D, what: String) -> void:
	assert_true(mi != null, what + " AO strip")
	var mat := mi.material_override as StandardMaterial3D
	assert_true(mat != null and mat.albedo_color == Color.BLACK and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA,
		what + ": takes light from the ground")
	assert_true(mat.vertex_color_use_as_albedo, what + ": darkness in the vertex colours")
	var lo := 1.0
	var hi := 0.0
	for a in strip_darkness(mi):
		lo = minf(lo, 1.0 - a)  # the light that is left
		hi = maxf(hi, 1.0 - a)
	assert_lt(lo, 0.75, what + ": dark at the wall (%.2f)" % lo)
	assert_gt(hi, 0.99, what + ": fades to nothing")
	assert_eq(mi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

func test_race_barriers_have_ground_strips_and_shaded_faces() -> void:
	var t := RaceTrack.new()
	t.track_def = load("res://data/tracks/canopy_run.tres")
	add_child(t)
	await get_tree().process_frame
	for side in ["L", "R"]:
		_strip_ok(t.find_child("WallAO" + side, true, false) as MeshInstance3D, "barrier " + side)
	var bar := t.find_child("BarrierMesh", true, false) as MeshInstance3D
	var arr := bar.mesh.surface_get_arrays(0)
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	assert_eq(cols.size(), (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), "barrier vertices carry AO")
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var foot := 1.0
	var top := 0.0
	for i in verts.size():
		if verts[i].y < 0.05:
			foot = minf(foot, cols[i].r)
		else:
			top = maxf(top, cols[i].r)
	assert_lt(foot, top - 0.2, "barrier darker at its foot than at its top")
	assert_true((bar.material_override as StandardMaterial3D).vertex_color_use_as_albedo, "barrier material shows it")
	var tyres := t.find_child("TyreWalls", true, false) as MultiMeshInstance3D
	var patches := t.find_child("TyreWallsAO", true, false) as MultiMeshInstance3D
	if tyres != null:
		assert_true(patches != null, "contact patches under the tyre stacks")
		assert_eq(patches.multimesh.instance_count * 3, tyres.multimesh.instance_count, "one patch per stack of 3")
	t.queue_free()

func test_brawl_yard_walls_have_ground_strips() -> void:
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	add_child(a)
	await get_tree().process_frame
	_strip_ok(a.find_child("YardWallAO", true, false) as MeshInstance3D, "yard walls")
	a.queue_free()
