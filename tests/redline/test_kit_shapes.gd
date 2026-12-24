extends TestCase
## RedlineKit works out boxes, tubes, balls, capsules and prisms itself (no read-back from the renderer):
## they must be the engine's shapes, facing outwards.

func _shapes() -> Array:
	var cap := CapsuleMesh.new()
	cap.radius = 0.3
	cap.height = 1.4
	cap.radial_segments = 8
	cap.rings = 3
	var prism := PrismMesh.new()
	prism.size = Vector3(2, 1, 3)
	return [["box", RedlineKit.box(Vector3(1, 2, 3))], ["tube", RedlineKit.tube(0.5, 0.3, 4.0, 8)], ["cone", ThemeKit.cone(1.0, 0.0, 2.0, 7)],
		["ball", ThemeKit.sphere(1.2, -1.0, 10)], ["egg", ThemeKit.sphere(1.0, 3.0, 9)], ["capsule", cap], ["prism", prism]]

func _measure(a: Array) -> Dictionary:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var box := AABB(v[0], Vector3.ZERO)
	for p in v:
		box = box.expand(p)
	var area := 0.0
	var inward := 0
	for k in range(0, ix.size(), 3):
		var x := (v[ix[k]] - v[ix[k + 2]]).cross(v[ix[k]] - v[ix[k + 1]])
		area += x.length() * 0.5
		if x.length() > 1e-5 and x.dot(n[ix[k]] + n[ix[k + 1]] + n[ix[k + 2]]) < 0.0:
			inward += 1
	return {"box": box, "area": area, "inward": inward, "tris": ix.size() / 3}

func test_shapes_are_the_engines() -> void:
	for e: Array in _shapes():
		var ours := _measure(RedlineKit.arrays_of(e[1]))
		var theirs := _measure((e[1] as Mesh).surface_get_arrays(0))
		assert_true((ours["box"] as AABB).size.distance_to((theirs["box"] as AABB).size) < 0.02 and (ours["box"] as AABB).position.distance_to((theirs["box"] as AABB).position) < 0.02,
			"%s: same size (%s, %s)" % [e[0], ours["box"], theirs["box"]])
		assert_near(ours["area"], theirs["area"], float(theirs["area"]) * 0.03, "%s: same surface" % e[0])
		assert_eq(ours["inward"], 0, "%s: every face looks outwards" % e[0])
		assert_true(int(ours["tris"]) <= int(theirs["tris"]), "%s: no more triangles" % e[0])
		assert_false(RedlineKit.arrays_of(e[1]) == (e[1] as Mesh).surface_get_arrays(0), "%s: worked out here" % e[0])

func test_a_dome_stands_on_its_whole_radius() -> void:
	var dome := ThemeKit.sphere(1.5, 1.5, 12)
	dome.is_hemisphere = true  # the engine's own is a little too narrow at the foot
	var m := _measure(RedlineKit.arrays_of(dome))
	assert_true((m["box"] as AABB).is_equal_approx(AABB(Vector3(-1.5, 0, -1.5), Vector3(3, 1.5, 3))), str(m["box"]))
	assert_eq(m["inward"], 0)

## The arcade's piers stand on either side of the road: built for their side, never mirrored in place (a
## MultiMesh draws a mirrored copy inside out).
func test_gallery_piers_face_outwards_on_both_sides() -> void:
	for open: float in [-1.0, 1.0]:
		var m := _measure(RedlineOpenWorld.pier_arrays(open))
		var box: AABB = m["box"]
		assert_eq(m["inward"], 0, "side %d: every face looks outwards" % open)
		assert_eq(_measure(RedlineOpenWorld.pier_arrays(open, true))["inward"], 0, "the road side too")
		assert_true(box.get_center().x * open > 0.0, "it stands outside the wall line")
		assert_true(box.end.y < 5.4, "and ends inside the lintel, not through the ceiling (%.2f)" % box.end.y)
		assert_true(box.size.z > 5.0 and box.size.z < RedlineOpenWorld.BAY, "spreading into arches")

func test_spectators_are_never_inside_out() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 50:
		assert_true(RaceTrack.spectator_turn(rng).determinant() > 0.0)
