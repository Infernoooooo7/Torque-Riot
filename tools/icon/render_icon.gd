extends SceneTree
## Renders the app-icon foreground: the scrap kart mid-drift with sparks and tyre smoke, on a
## transparent background. Run with a display (Xvfb here):
##   $GODOT --path . --script res://tools/icon/render_icon.gd -- --out=/abs/path/fg.png
## tools/icon/compose_icon.py then builds the Android adaptive layers from it.

const SIZE := 1024
const PAINT := Color(1.0, 0.55, 0.05)

var _vp: SubViewport
var _out := "user://icon_fg.png"
var _fx := true  ## --no-fx renders the car alone (its silhouette drives the icon's outline)
var _frames := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a == "--no-fx":
			_fx = false
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_8X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.own_world_3d = true
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.75)
	env.ambient_light_energy = 1.1
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-50, -30, 0)
	key.light_energy = 3.0
	key.light_color = Color(1.0, 0.95, 0.88)
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 150, 0)
	rim.light_energy = 2.5
	rim.light_color = Color(0.4, 0.75, 1.0)
	_vp.add_child(rim)
	var car := Node3D.new()
	_vp.add_child(car)
	var body := (load("res://assets/models/scrap_kart.glb") as PackedScene).instantiate() as Node3D
	car.add_child(body)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = PAINT
	paint.metallic = 0.2
	paint.roughness = 0.28
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.6
	paint.emission_enabled = true  # keeps the orange vivid at icon size
	paint.emission = PAINT
	paint.emission_energy_multiplier = 0.35
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var n: String = mi.mesh.surface_get_name(i)
			if n in ["paint", "plate", "plate2", "rust"]:
				mi.set_surface_override_material(i, paint)
	car.rotation_degrees = Vector3(0, 28, 8)  # nose swung out, body leaning into the slide
	if _fx:
		_sparks(car)
		_smoke(car)
	var cam := Camera3D.new()
	cam.fov = 34.0
	_vp.add_child(cam)
	cam.look_at_from_position(Vector3(-5.2, 2.5, -2.2), Vector3(0.2, 0.45, 0.35))

## Sparks fanning out from the rear wheels, frozen mid-spray (preprocess).
func _sparks(car: Node3D) -> void:
	for side in [-1.0, 1.0]:
		var p := CPUParticles3D.new()
		p.amount = 34
		p.lifetime = 0.32
		p.preprocess = 0.32
		p.position = Vector3(side * 0.75, 0.1, 0.95)
		p.direction = Vector3(0.6 + side * 0.4, 0.45, 1.0)
		p.spread = 22.0
		p.initial_velocity_min = 5.0
		p.initial_velocity_max = 9.0
		p.gravity = Vector3(0, -6.0, 0)
		p.particle_flag_align_y = true  # streaks point along their flight
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.2
		var b := BoxMesh.new()
		b.size = Vector3(0.035, 0.34, 0.035)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.85, 0.35)
		b.material = m
		p.mesh = b
		p.emitting = true
		car.add_child(p)

func _smoke(car: Node3D) -> void:
	var p := CPUParticles3D.new()
	p.amount = 9
	p.lifetime = 1.2
	p.preprocess = 1.2
	p.position = Vector3(0, 0.3, 1.1)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.8, 0.1, 0.2)
	p.direction = Vector3(0.3, 0.4, 1.0)
	p.spread = 25.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.0
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.4
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var puff := GradientTexture2D.new()  # soft round puff (HarborLife needs autoloads, absent here)
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(0.5, 0.0)
	puff.gradient = Gradient.new()
	puff.gradient.set_color(0, Color(1, 1, 1, 1))
	puff.gradient.set_color(1, Color(1, 1, 1, 0))
	m.albedo_texture = puff
	m.albedo_color = Color(0.92, 0.92, 0.95, 0.4)
	q.material = m
	p.mesh = q
	p.emitting = true
	car.add_child(p)

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 12:
		var img := _vp.get_texture().get_image()
		img.save_png(_out)
		print("ICON foreground saved ", _out)
		return true
	return false
