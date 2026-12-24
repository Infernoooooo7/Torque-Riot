extends TestCase
## 2.14: every tower of rock stands on the ground all the way round (one hung over a canyon, sky under its edge).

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
