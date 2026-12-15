extends TestCase
## 1.0.11: the Mobile renderer keeps colour at half scale in its 10-bit buffer and a multiply blend
## doesn't undo it, so multiplying by k gave k / 2: the corner shading (1.0.1), the contact shadows
## under props (0.14.0) and the brake marks came out twice too dark on phones. Every multiply material
## feeds 2x on Mobile, so a white texel leaves the floor as it was.

const EPS := 0.01

func test_multiply_gain_matches_the_renderer() -> void:
	assert_eq(RenderingServer.get_current_rendering_method(), "mobile", "tests run the shipping renderer")
	assert_near(BakedAO.mul_gain(), 2.0, EPS, "Mobile: feed 2x")
	assert_near(BakedAO.mul_albedo().srgb_to_linear().r, BakedAO.mul_gain(), EPS, "albedo_color is sRGB")

func test_every_multiply_material_in_a_dressed_circuit_uses_the_gain() -> void:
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
			if sm == null or sm.blend_mode != BaseMaterial3D.BLEND_MODE_MUL:
				continue
			found[n.name] = true
			assert_near(sm.albedo_color.srgb_to_linear().r, BakedAO.mul_gain(), EPS, "%s feeds the gain" % n.name)
	for want in ["BrakeMarks", "ContactShadows"]:
		assert_true(found.has(want), "%s is multiplied (found %s)" % [want, found.keys()])
	t.queue_free()
	GreyboxArena.force_dressing = false
	await get_tree().process_frame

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
