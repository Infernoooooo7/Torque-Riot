extends Node3D
## Review scene: every car in the roster side by side under studio light (scripts/screenshot.sh
## SCENE=res://tools/models/car_lineup.tscn). Not shipped.

const GAP_X := 2.7
const GAP_Z := 2.8
const VIEW_DIR := Vector3(0, 4.0, 6.8)  ## from the middle of the grid towards the camera
const LOOK_AT := Vector3(0, 0.2, 0)
const FIT_STEP := 0.25  ## m
const FIT_STEPS := 160
const CAR_BOX := Vector3(0.8, 0.9, 1.25)  ## half width, height, half length (turret and wings included)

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
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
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
	var cols := ceili(sqrt(float(roster.count())))  # 1.0.27: a square-ish grid, so a ninth car fits
	var rows := ceili(float(roster.count()) / cols)
	var shown: Array[KartVisual] = []
	for i in roster.count():
		if close and i != only:
			continue
		var v := KartVisual.new()
		add_child(v)
		v.setup_preview()
		v.apply_look({"car": i, "paint": i % 8, "rim": rim, "caliper": caliper}, 6)
		v.position = Vector3.ZERO if close else Vector3((i % cols - (cols - 1) * 0.5) * GAP_X, 0, (i / cols - (rows - 1) * 0.5) * GAP_Z)
		v.rotation_degrees.y = -35.0 if args.has("--rear") else 145.0  # three-quarter rear / front view
		if args.has("--brake"):  # 1.0.18: brake lights on
			v.set_braking(true)
		shown.append(v)
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # a still shot: frustum tests see the moves now
	add_child(cam)
	cam.current = true
	if close:  # one car (--car=N), three-quarter front, near wheel height
		cam.look_at_from_position(Vector3(-0.9, 0.85, 2.9), Vector3(0, 0.35, 0))
		return
	# Back the camera off along its view line until every car is in frame (any screen shape).
	var dir := VIEW_DIR.normalized()
	var dist := VIEW_DIR.length()
	for _step in FIT_STEPS:
		cam.look_at_from_position(LOOK_AT + dir * dist, LOOK_AT)
		if _all_in_frame(cam, shown):
			break
		dist += FIT_STEP

static func _all_in_frame(cam: Camera3D, cars: Array[KartVisual]) -> bool:
	for v in cars:
		for corner in 8:
			var c := Vector3(CAR_BOX.x * (1.0 if corner & 1 else -1.0), CAR_BOX.y if corner & 2 else 0.0,
				CAR_BOX.z * (1.0 if corner & 4 else -1.0))
			if not cam.is_position_in_frustum(v.global_transform * c):
				return false
	return true
