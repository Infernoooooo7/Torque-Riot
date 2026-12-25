extends TestCase
## 1.0.11: the Mobile renderer keeps colour at half scale in its 10-bit buffer and a multiply blend doesn't undo
## it, so multiplying by k gave k / 2: the corner shading (1.0.1), the contact shadows under props (0.14.0) and
## the brake marks came out twice too dark on phones. 2.15: nor does a multiplied layer fade into fog, so all of
## them are black laid over the ground, which needs no gain. The promise stays: where a shade ends, the floor
## is left as it was, and nowhere does it lose more than it was meant to.

func test_every_shade_on_a_dressed_circuit_leaves_the_floor_as_it_was_where_it_ends() -> void:
	assert_eq(RenderingServer.get_current_rendering_method(), "mobile", "tests run the shipping renderer")
	GreyboxArena.force_dressing = true
	var t := RaceTrack.new()
	t.track_def = load("res://data/tracks/scrap_alley.tres")
	t.theme_id = "scrapyard"  # scanned props: contact shadows
	add_child(t)
	await get_tree().process_frame
	var found := {}
	for n: Node in t.find_children("*", "GeometryInstance3D", true, false):
		for m: Material in _materials(n as GeometryInstance3D):
			var sm := m as StandardMaterial3D
			if sm == null:
				continue
			assert_ne(sm.blend_mode, BaseMaterial3D.BLEND_MODE_MUL, "%s: no multiply blending" % n.name)
			if sm.resource_name == BakedAO.NAME:
				var a := _alphas(n as GeometryInstance3D, sm)
				found[n.name] = true
				assert_near(a.x, 0.0, 0.01, "%s ends in nothing" % n.name)
				assert_gt(a.y, 0.2, "%s is seen" % n.name)
				assert_lt(a.y, 0.75, "%s never blacks the ground out" % n.name)
	for want in ["BrakeMarks", "ContactShadows", "TyreWallsAO", "WallAOL", "WallAOR", "CoverAO"]:
		assert_true(found.has(want), "%s shades the ground (found %s)" % [want, found.keys()])
	t.queue_free()
	GreyboxArena.force_dressing = false
	await get_tree().process_frame

## Weakest and strongest alpha of a shade: in its texture or its vertex colours.
func _alphas(g: GeometryInstance3D, m: StandardMaterial3D) -> Vector2:
	var out := Vector2(1.0, 0.0)
	if m.albedo_texture is GradientTexture2D:
		for c in (m.albedo_texture as GradientTexture2D).gradient.colors:
			out = Vector2(minf(out.x, c.a), maxf(out.y, c.a))
		return out
	for a in strip_darkness(g as MeshInstance3D):
		out = Vector2(minf(out.x, a), maxf(out.y, a))
	return out

func _materials(g: GeometryInstance3D) -> Array[Material]:
	var out: Array[Material] = []
	if g.material_override != null:
		out.append(g.material_override)
	var mesh: Mesh = null
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		mesh = (g as MultiMeshInstance3D).multimesh.mesh
	if mesh != null:
		for i in mesh.get_surface_count():
			if mesh.surface_get_material(i) != null:
				out.append(mesh.surface_get_material(i))
	return out
