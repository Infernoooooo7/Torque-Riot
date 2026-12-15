extends Node3D
## Review scene: every car in the roster side by side under studio light (scripts/screenshot.sh
## SCENE=res://tools/models/car_lineup.tscn). Not shipped.

func _ready() -> void:
	var env := Environment.new()
	# 0.14.2: lit by a real sky like the game's maps, so chrome, glass and paint have something to reflect
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://assets/hdri/industrial_sunset_puresky_2k.hdr")
	var sky := Sky.new()
	sky.sky_material = pano
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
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
	var args := OS.get_cmdline_user_args()
	var close := args.has("--close")
	var only := 1
	var rim := 0
	var caliper := 0
	for a in args:
		if a.begins_with("--car="):
			only = int(a.trim_prefix("--car="))
		if a.begins_with("--rim="):  # 1.0.3 Garage parts
			rim = int(a.trim_prefix("--rim="))
		if a.begins_with("--caliper="):
			caliper = int(a.trim_prefix("--caliper="))
	for i in roster.count():
		if close and i != only:
			continue
		var v := KartVisual.new()
		add_child(v)
		v.setup_preview()
		v.apply_look({"car": i, "paint": i % 8, "rim": rim, "caliper": caliper}, 6)
		v.position = Vector3.ZERO if close else Vector3((i % 4 - 1.5) * 2.7, 0, (i / 4) * 2.8 - 1.4)
		v.rotation_degrees.y = -35.0 if args.has("--rear") else 145.0  # three-quarter rear / front view
		if args.has("--brake"):  # 1.0.18: brake lights on
			v.set_braking(true)
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	if close:  # one car (--car=N), three-quarter front, near wheel height
		cam.look_at_from_position(Vector3(-0.9, 0.85, 2.9), Vector3(0, 0.35, 0))
	else:
		cam.look_at_from_position(Vector3(0, 4.2, 7.0), Vector3(0, 0.2, 0))
	cam.current = true
