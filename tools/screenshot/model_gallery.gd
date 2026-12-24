extends Node3D
## Turntable-style line-up of the generated models under night lighting (for screenshot review).

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.07, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.4, 0.5)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-40, -50, 0)
	moon.light_energy = 1.2
	moon.light_color = Color(0.7, 0.8, 1.0)
	moon.shadow_enabled = true
	add_child(moon)
	var warm := OmniLight3D.new()
	warm.position = Vector3(4, 6, 8)
	warm.light_color = Color(1.0, 0.62, 0.25)
	warm.light_energy = 6.0
	warm.omni_range = 30.0
	add_child(warm)
	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	floor_mesh.mesh = pm
	add_child(floor_mesh)
	for spec: Array in [["shipping_container", Vector3(-6, 0, 0), 25.0], ["scrap_kart", Vector3(0.5, 0, 3.5), -35.0],
			["floodlight_tower", Vector3(4, 0, -2), 0.0], ["gantry_crane", Vector3(-4, 0, -32), 20.0]]:
		var inst: Node3D = load("res://assets/models/%s.glb" % spec[0]).instantiate()
		inst.position = spec[1]
		inst.rotation_degrees.y = spec[2]
		add_child(inst)
	var cam := Camera3D.new()
	cam.position = Vector3(3.5, 3.2, 10.5)
	cam.fov = 60.0
	add_child(cam)
	cam.look_at(Vector3(-1.5, 2.5, -2), Vector3.UP)
