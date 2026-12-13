extends TestCase
## GPU pass (0.9.4): the floor drew as 100 separate 1 m-thick tile boxes, each also drawn into the
## sun's shadow map. Now: flat chunks of 2x2 tiles (25 draws, top faces only) that cast no shadow.
## Collision is unchanged: one body, one box shape per tile (seam-free, DECISIONS.md).

func test_floor_draws_as_flat_chunks_without_shadows() -> void:
	var world := Node3D.new()
	add_child(world)
	var body := ArenaBuilder.floor_grid(world, 10, 10, 8.0, Vector3.ZERO)
	var shapes := body.find_children("*", "CollisionShape3D", false, false)
	var meshes := body.find_children("*", "MeshInstance3D", false, false)
	assert_eq(shapes.size(), 100, "collision: one box per tile")
	assert_eq(meshes.size(), 25, "visuals: 2x2-tile chunks")
	for mi: MeshInstance3D in meshes:
		assert_eq(mi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, mi.name + " casts no shadow")
		assert_true(mi.mesh is PlaneMesh, mi.name + " is a flat top surface")
		assert_near(mi.global_position.y, 0.0, 0.001, "top surface at y = 0")
	world.queue_free()

func test_odd_grids_are_fully_covered() -> void:
	var world := Node3D.new()
	add_child(world)
	var body := ArenaBuilder.floor_grid(world, 3, 5, 2.0, Vector3.ZERO)
	var area := 0.0
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", false, false):
		var sz := (mi.mesh as PlaneMesh).size
		area += sz.x * sz.y
	assert_near(area, 3 * 2.0 * 5 * 2.0, 0.001, "chunks cover the whole floor exactly")
	world.queue_free()

## ThemeKit.xf scales in the object's own axes: a long thin vein rotated 90° stays long along its
## rotated axis (world-axis scaling sheared rotated scenery and lined every vein up with the world axes).
func test_theme_transform_scales_locally() -> void:
	var t := ThemeKit.xf(Vector3.ZERO, Vector3(0, 90, 0), Vector3(0.1, 1, 5))
	var long_axis := t.basis * Vector3(0, 0, 1)
	assert_near(absf(long_axis.x), 5.0, 0.01, "the 5 m length turned with the object onto world X")
	assert_near(absf(long_axis.z), 0.0, 0.01, "no shear")
