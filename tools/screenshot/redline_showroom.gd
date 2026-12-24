extends Node3D
## Review scene for the REDLINE cars in the real renderer (scripts/screenshot.sh redline/lineup 20 with
## SCENE=res://tools/screenshot/redline_showroom.tscn). Not shipped. Args:
##   --car=falcata_v10 (default: every car)  --view=front|side|rear|tail|lamp|high|chase  --paint=ff5500
##   --grid: eight cars on a starting grid seen from the chase camera, prints the draw count (MEDIUM; --near: all in full detail)
##   --level=0..5 (all upgrades)  --brake  --steer (front wheels turned)  --lod=0|1|2 (force one level)  --sky=<assets/hdri name>  --made (only finished cars)
##   --traffic=front|rear|belly: the ordinary cars instead (--lod=1 for the far ones)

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
	if not _arg("traffic", "").is_empty():
		_traffic(_arg("traffic", ""), _arg("lod", "0") == "1")
		return
	var only := _arg("car", "")
	var show: Array[RedlineCarSpec] = []
	for s in RedlineCars.cars():
		if (only.is_empty() or str(s.id) == only) and (ResourceLoader.exists(s.model) or not args.has("--made")):
			show.append(s)
	# --liveries: the one --car in every pattern, then in every finish
	var styles: Array[Dictionary] = []
	if args.has("--liveries"):
		for l in RedlineLivery.RULES.patterns:
			styles.append({"livery": l, "second": _arg("second", "f2f2ef")})
		for f in RedlineLivery.RULES.finishes:
			styles.append({"finish": f, "second": _arg("second", "f2f2ef")})
		while show.size() < styles.size():
			show.append(show[0])
	var cols := mini(4, show.size())
	for i in show.size():
		var v := RedlineCarVisual.new()
		add_child(v)
		v.setup_preview()
		var level := int(_arg("level", "0"))
		var levels := {}
		for id in RedlineUpgrades.RULES.ids:
			levels[id] = level
		var look := {"car": str(show[i].id), "paint": _arg("paint", show[i].default_paint.to_html(false)), "levels": levels}
		look.merge(styles[i] if i < styles.size() else {})
		v.apply_look(look, i)
		if args.has("--brake"):
			v.set_braking(true)
		if args.has("--steer"):
			v.pose_wheels(Vector3(-0.42, 0.7, 0.7))
		_force_lod(v, int(_arg("lod", "-1")))
		if show.size() > 1:
			v.position = Vector3((i % cols - (cols - 1) * 0.5) * COLUMN, 0, (i / cols) * ROW)
			v.rotation_degrees.y = 28.0
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	if args.has("--grid"):
		_grid(cam)
		return
	if show.size() > 1:
		cam.fov = 24.0
		cam.look_at_from_position(Vector3(0, 5.2, -16.5), Vector3(0, 0.25, 1.7))
		return
	var view: Array = VIEWS[_arg("view", "front")]
	cam.fov = view[2]
	cam.look_at_from_position(view[0], view[1])

## Two columns, 8 m apart, the camera behind the last car; every car a rival (they switch their detail).
func _grid(cam: Camera3D) -> void:
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.overrides["render_scale"] = 1.0
	GraphicsSettings.apply()
	var near := OS.get_cmdline_user_args().has("--near")  # the worst case: every car in full detail
	var cars: Array[Node] = get_children().filter(func(n: Node) -> bool: return n is RedlineCarVisual)
	for i in cars.size():
		var v := cars[i] as RedlineCarVisual
		v.preview_only = near
		v._on_graphics(GraphicsSettings.current)
		v.rotation = Vector3.ZERO
		v.position = Vector3(-2.2 if i % 2 == 0 else 2.2, 0.0, -4.0 * i)
	cam.fov = 60.0
	cam.look_at_from_position(Vector3(-0.5, 2.3, 7.5), Vector3(0, 0.8, -12.0))
	for _k in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var rid := get_viewport().get_viewport_rid()
	var calls := RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	print("SCREENSHOT grid of %d%s: view=%d shadows=%d, total draws=%d tris=%d" % [cars.size(), ", all near" if near else "",
		RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, calls),
		RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, calls),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])

func _traffic(side: String, far: bool) -> void:
	var r := RedlineCivilians.RULES
	for i in 8:
		var k := i % r.kinds.size()
		var scene := (load(RedlineCivilianView.DIR % r.kinds[k]) as PackedScene).instantiate()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = (scene.find_child("Far" if far else "Near", true, false) as MeshInstance3D).mesh
		scene.free()
		mm.instance_count = 1
		var turned := Basis(Vector3.UP, deg_to_rad(208.0 if side == "rear" else 28.0))
		if side == "belly":
			turned = Basis(Vector3.UP, deg_to_rad(80.0)) * Basis(Vector3.BACK, deg_to_rad(100.0))
		mm.set_instance_transform(0, Transform3D(turned, Vector3((k - 1.5) * 3.6, 0.0, 6.4 * (i / r.kinds.size())) + Vector3.UP * (1.2 if side == "belly" else 0.0)))
		mm.set_instance_custom_data(0, r.colors[i].srgb_to_linear())
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = RedlineCivilianView._look(r.axles[k])
		add_child(mi)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 26.0
	cam.look_at_from_position(Vector3(0, 4.6, -19.0), Vector3(0, 0.9, 2.0))

func _force_lod(v: RedlineCarVisual, lod: int) -> void:
	if lod < 0:
		return
	for i in 3:
		v.lod_body(i).visible = i == lod
	(v.find_child("Wheels", true, false) as Node3D).visible = lod == 0
	for n: String in ["Body_Shadow", "Wheels_Shadow"]:
		(v.find_child(n, true, false) as Node3D).visible = lod == 0
	(v.find_child("Wheels_LOD1", true, false) as Node3D).visible = lod == 1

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
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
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
