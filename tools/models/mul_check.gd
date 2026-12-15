extends Node3D
## Review scene (not shipped): is BLEND_MODE_MUL with vertex colours neutral at white? Three quads over
## a grey floor: vertex colour 1.0, 0.72, 0.5 (left to right); a 4th uses albedo_color 0.72 (no vertex).
func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.3, 0.3)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10, 4)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(0.5, 0.5, 0.5)
	pm.material = fm
	floor_mi.mesh = pm
	add_child(floor_mi)
	var x := -3.6
	for k in [1.0, 0.72, 0.5]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in [Vector3(-0.8, 0.02, -1), Vector3(0.8, 0.02, -1), Vector3(0.8, 0.02, 1), Vector3(-0.8, 0.02, -1), Vector3(0.8, 0.02, 1), Vector3(-0.8, 0.02, 1)]:
			st.set_color(Color(k, k, k))
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = BakedAO.material()
		mi.position.x = x
		add_child(mi)
		x += 2.4
	var plain := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(1.6, 2)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.albedo_color = Color(0.72 * BakedAO.mul_gain(), 0.72 * BakedAO.mul_gain(), 0.72 * BakedAO.mul_gain()).linear_to_srgb()
	q.material = m
	plain.mesh = q
	plain.position = Vector3(x, 0.02, 0)
	add_child(plain)
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 8, 0.01), Vector3.ZERO, Vector3.UP)
	cam.current = true
