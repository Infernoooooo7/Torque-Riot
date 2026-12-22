extends Node3D
## Review scene for the REDLINE cars in the real renderer (scripts/screenshot.sh redline/lineup 20 with
## SCENE=res://tools/screenshot/redline_showroom.tscn). Not shipped. Args:
##   --car=falcata_v10 (default: every car)  --view=front|side|rear|tail|lamp|high|chase  --paint=ff5500
##   --level=0..5 (all upgrades)  --brake  --lod=0|1|2 (force one level)  --sky=<assets/hdri name>  --made (only finished cars)

const VIEWS := {  # camera, target, fov
	"front": [Vector3(-3.7, 1.25, -5.2), Vector3(0, 0.5, -0.1), 34.0],
	"side": [Vector3(-9.0, 0.9, 0.0), Vector3(0, 0.55, 0), 31.0],
	"rear": [Vector3(-3.6, 1.5, 5.4), Vector3(0, 0.5, 0.1), 34.0],
	"tail": [Vector3(-1.5, 0.95, 4.3), Vector3(-0.3, 0.6, 1.6), 36.0],
	"lamp": [Vector3(-1.9, 0.95, -4.0), Vector3(-0.55, 0.6, -1.7), 34.0],
	"high": [Vector3(-3.4, 2.9, -4.8), Vector3(0, 0.4, 0), 36.0],
	"cabin": [Vector3(-1.9, 1.9, -2.3), Vector3(-0.1, 0.8, 0.1), 38.0],
	"chase": [Vector3(0, 2.1, 6.2), Vector3(0, 0.8, 0), 52.0],
}
const COLUMN := 3.3
const ROW := 5.6

func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return fallback

func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X
	get_viewport().scaling_3d_scale = 1.0
	var args := OS.get_cmdline_user_args()
	_light(_arg("sky", "industrial_sunset_puresky_2k"))
	var only := _arg("car", "")
	var show: Array[RedlineCarSpec] = []
	for s in RedlineCars.cars():
		if (only.is_empty() or str(s.id) == only) and (ResourceLoader.exists(s.model) or not args.has("--made")):
			show.append(s)
	var cols := mini(4, show.size())
	for i in show.size():
		var v := RedlineCarVisual.new()
		add_child(v)
		v.setup_preview()
		var level := int(_arg("level", "0"))
		var levels := {}
		for id in RedlineUpgrades.RULES.ids:
			levels[id] = level
		v.apply_look({"car": str(show[i].id), "paint": _arg("paint", show[i].default_paint.to_html(false)), "levels": levels}, i)
		if args.has("--brake"):
			v.set_braking(true)
		_force_lod(v, int(_arg("lod", "-1")))
		if show.size() > 1:
			v.position = Vector3((i % cols - (cols - 1) * 0.5) * COLUMN, 0, (i / cols) * ROW)
			v.rotation_degrees.y = 28.0
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	if show.size() > 1:
		cam.fov = 24.0
		cam.look_at_from_position(Vector3(0, 5.2, -16.5), Vector3(0, 0.25, 1.7))
		return
	var view: Array = VIEWS[_arg("view", "front")]
	cam.fov = view[2]
	cam.look_at_from_position(view[0], view[1])

func _force_lod(v: RedlineCarVisual, lod: int) -> void:
	if lod < 0:
		return
	for i in 3:
		v.lod_body(i).visible = i == lod
	if lod == 2:
		for w in v.find_children("Pivot_*", "", true, false):
			(w as Node3D).visible = false

func _light(sky_name: String) -> void:
	var env := Environment.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://assets/hdri/%s.hdr" % sky_name)
	var sky := Sky.new()
	sky.sky_material = pano
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, 150, 0)
	key.light_energy = 2.2
	key.light_color = Color(1.0, 0.94, 0.86)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 40.0
	add_child(key)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.13, 0.13, 0.135)
	fm.roughness = 0.75
	pm.material = fm
	ground.mesh = pm
	add_child(ground)
