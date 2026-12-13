extends Node3D
## Review scene: every car in the roster side by side under studio light (scripts/screenshot.sh
## SCENE=res://tools/models/car_lineup.tscn). Not shipped.

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.13, 0.15)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.ambient_light_energy = 1.4
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-45, 35, 0)
	key.light_energy = 3.0
	key.shadow_enabled = true
	add_child(key)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 12)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.2, 0.2, 0.22)
	fm.roughness = 0.4
	pm.material = fm
	floor_mi.mesh = pm
	add_child(floor_mi)
	var roster := Prefs.GARAGE.CARS
	for i in roster.count():
		var v := KartVisual.new()
		add_child(v)
		v.setup_preview()
		v.apply_look({"car": i, "paint": i % 8}, 6)
		v.position = Vector3((i % 4 - 1.5) * 2.7, 0, (i / 4) * 2.8 - 1.4)
		v.rotation_degrees.y = 145.0  # three-quarter front view
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 4.2, 7.0), Vector3(0, 0.2, 0))
	cam.current = true
