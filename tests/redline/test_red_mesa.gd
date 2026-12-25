extends TestCase
## 2.14: every tower of rock stands on the ground all the way round (one hung over a canyon, sky under its edge).

const RED_MESA := preload("res://src/redline/world/red_mesa.gd")

func after_each() -> void:
	GreyboxArena.force_dressing = false

func test_no_butte_hangs_in_the_air() -> void:
	GreyboxArena.force_dressing = true
	var t := RedlineTrack.new()
	t.track_def = load("res://data/redline/tracks/red_mesa.tres")
	add_child(t)
	await physics_frames(1)
	var ground := (t.world as RedlineOpenWorld).ground
	var feet := 0
	var hung := 0
	for mi: MeshInstance3D in t.find_children("Buttes_*", "MeshInstance3D", true, false):
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			idx = PackedInt32Array(range(v.size()))
		var uses := {}  # an edge only one triangle has is the rim of the foot (or of the closed top)
		for i in range(0, idx.size(), 3):
			for e in 3:
				var a := v[idx[i + e]].snapped(Vector3.ONE * 0.01)
				var b := v[idx[i + (e + 1) % 3]].snapped(Vector3.ONE * 0.01)
				var key := [a, b] if a < b else [b, a]
				uses[key] = int(uses.get(key, 0)) + 1
		var rim := {}
		var at := {}
		for key: Array in uses:
			if uses[key] == 1:
				for p: Vector3 in key:
					rim[p] = true
		for p: Vector3 in rim:
			var xz := Vector2(p.x, p.z).snapped(Vector2.ONE * 0.1)
			at[xz] = int(at.get(xz, 0)) + 1
		for p: Vector3 in rim:
			if at[Vector2(p.x, p.z).snapped(Vector2.ONE * 0.1)] == 1:
				feet += 1
				if p.y > ground.at(p.x, p.z) + 0.1:
					hung += 1
	assert_gt(float(feet), 500.0, "found the feet")
	assert_eq(hung, 0, "of %d points round the feet" % feet)
	t.free()

## 2.17: a tower is rock the weather has cut: ledges, gullies from top to foot with less light in them, rubble leaning on it.
func test_a_tower_is_carved_rock() -> void:
	var relief := FastNoiseLite.new()
	relief.frequency = 0.034
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var high := 60.0
	var made := RED_MESA.butte(st, 0, Vector3.ZERO, 20.0, high, 3.0, relief)
	assert_eq(made, (st.commit_to_arrays()[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), "the next tower starts where this one ends")
	st.generate_normals()
	var arr := st.commit().surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var shade: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	assert_eq(shade.size(), v.size(), "every point says how much light reaches it")
	var least := 1.0
	var most := 0.0
	for c in shade:
		least = minf(least, c.r)
		most = maxf(most, c.r)
	assert_lt(least, 0.6, "gullies are darker")
	assert_gt(most, 0.95, "edges are not")
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ledges := {}
	var widest := 0.0
	for i in v.size():
		widest = maxf(widest, Vector2(v[i].x, v[i].z).length())
		if v[i].y > high * 0.3 and v[i].y < high * 0.92 and n[i].y > 0.6:
			ledges[int(v[i].y / 6.0)] = true
	assert_gt(float(ledges.size()), 2.0, "it goes up in steps")
	assert_lt(widest, 20.0 * RED_MESA.FOOT_WIDE, "its foot stays inside what its place was checked for")
	assert_lt(RenderBudget.mesh_tris(st.commit()), 3000, "cheap enough for 34 of them")
