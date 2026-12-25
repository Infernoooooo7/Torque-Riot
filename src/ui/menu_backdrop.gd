class_name MenuBackdrop
extends SubViewportContainer
## Animated 3D scene behind the main menu (owner, 0.10.3): your car, in your paint, on a slowly turning
## glossy turntable in a dark studio, coloured spotlights sweeping, sparks drifting up, the camera
## circling gently. Cheap: one small scene, a few lights, one particle system scaled by the preset.

const SKY := preload("res://src/ui/studio_sky.gdshader")
const FLOOR := preload("res://assets/textures/asphalt_track/asphalt_track_1k_albedo.jpg")
const FLOOR_TINT := Color(0.3, 0.26, 0.26)
const START_DEG := 150.0  ## the car's face first
const TURN_DEG_PER_S := 14.0
const CAM_ORBIT_DEG := 10.0  ## camera sways this far either side
const CAM_PERIOD := 14.0  ## s for one sway
const CAM_DIST := 5.2
const CAM_HEIGHT := 1.7
const FRAME_SHIFT := -1.0  ## m: the car sits right of centre, clear of the options panel
const FRAME_LIFT := -0.42  ## m: and above the row of tiles
const SPOT_COLORS: Array[Color] = [Color(1.0, 0.45, 0.1), Color(0.2, 0.65, 1.0), Color(1.0, 0.2, 0.5)]
const SPARKS := 40
const WHITE := 1.2  ## how bright white paint gets under these lights (Bloom)
const STILL_DIM := Color(0.45, 0.45, 0.5)  ## the plain picture, under white words

var turntable: Node3D
var car: KartVisual
var _cam: Camera3D
var _t: float = 0.0

## Behind RIOT's home. `plain` (2.13.1): the game died on that page, so this build shows it a still picture
## there instead of 3D; the player gets in, and the phone report has the reason.
static func for_home(plain: bool) -> Control:
	if not plain:
		return MenuBackdrop.new()
	var still := TextureRect.new()
	still.name = "MenuBackdrop"
	still.texture = MenuArt.pic("launch_riot")
	still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	still.self_modulate = STILL_DIM
	still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	still.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return still

func _ready() -> void:
	name = "MenuBackdrop"
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # anchors alone keep a zero size
	var vp := SubViewport.new()
	vp.own_world_3d = true
	add_child(vp)
	GraphicsSettings.tune_menu_view(vp)
	var env := Environment.new()
	# One sky, two faces: a dusk glow behind the car, and bright studio panels that are only mirrored
	# in it (chrome and paint would reflect black otherwise).
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.6, 0.66)
	env.ambient_light_energy = 0.9
	FilmTone.dress(env, 1.1)
	Bloom.dress(env, WHITE)
	Bloom.live(env)
	EdgeLight.live(env)
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	# Glossy floor with a glowing ring around the turntable.
	var floor_mi := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 90.0
	disc.bottom_radius = 90.0
	disc.height = 0.05
	disc.radial_segments = 48
	var fm := StandardMaterial3D.new()
	fm.albedo_color = FLOOR_TINT
	fm.albedo_texture = FLOOR
	fm.uv1_triplanar = true
	fm.uv1_scale = Vector3.ONE * 0.35
	fm.metallic_specular = 0.12
	fm.roughness = 0.55
	disc.material = fm
	floor_mi.mesh = disc
	floor_mi.position.y = -0.03
	vp.add_child(floor_mi)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.74
	tm.outer_radius = 1.8
	tm.rings = 64
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(1.0, 0.5, 0.12)
	rm.emission_enabled = true
	rm.emission = Color(1.0, 0.36, 0.05)
	rm.emission_energy_multiplier = 1.2
	tm.material = rm
	ring.mesh = tm
	ring.scale = Vector3(1, 0.3, 1)
	vp.add_child(ring)
	turntable = Node3D.new()
	turntable.name = "Turntable"
	turntable.rotation_degrees.y = START_DEG
	vp.add_child(turntable)
	car = KartVisual.new()
	car.name = "ShowcaseCar"
	turntable.add_child(car)
	car.look = Prefs.look()
	car.setup_preview()
	car.apply_look(Prefs.look(), 6)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-55, 35, 0)
	key.light_energy = 3.4
	key.shadow_enabled = true
	vp.add_child(key)
	var fill := OmniLight3D.new()  # from beside the camera, so the side you see is never black
	fill.position = Vector3(-3.4, 2.4, 4.2)
	fill.light_color = Color(1.0, 0.9, 0.78)
	fill.light_energy = 11.0
	fill.omni_range = 12.0
	vp.add_child(fill)
	for i in SPOT_COLORS.size():
		var pivot := Node3D.new()
		pivot.position = Vector3(cos(TAU * i / 3.0) * 6.0, 6.0, sin(TAU * i / 3.0) * 6.0)
		vp.add_child(pivot)
		var spot := SpotLight3D.new()
		spot.light_color = SPOT_COLORS[i]
		spot.light_energy = 14.0
		spot.spot_range = 14.0
		spot.spot_angle = 22.0
		pivot.add_child(spot)
		spot.look_at_from_position(pivot.global_position if pivot.is_inside_tree() else pivot.position, Vector3.ZERO)
		var tw := pivot.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		tw.tween_property(pivot, "rotation:y", 0.35, 3.0 + i).from(-0.35)
		tw.tween_property(pivot, "rotation:y", -0.35, 3.0 + i)
	var sparks := CPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.amount = ThemeKit.particles(SPARKS)
	sparks.lifetime = 4.0
	sparks.preprocess = 4.0
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 4.0
	sparks.direction = Vector3.UP
	sparks.spread = 25.0
	sparks.initial_velocity_min = 0.3
	sparks.initial_velocity_max = 0.9
	sparks.gravity = Vector3.ZERO
	var sq := QuadMesh.new()
	sq.size = Vector2(0.04, 0.04)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.albedo_color = Color(1.0, 0.6, 0.25)
	sq.material = sm
	sparks.mesh = sq
	sparks.position.y = 1.0
	vp.add_child(sparks)
	_cam = Camera3D.new()
	_cam.fov = 42.0
	vp.add_child(_cam)
	_cam.current = true
	_place_camera()

func _process(delta: float) -> void:
	_t += delta
	turntable.rotation.y += deg_to_rad(TURN_DEG_PER_S) * delta
	_place_camera()

func _place_camera() -> void:
	var a := deg_to_rad(CAM_ORBIT_DEG) * sin(TAU * _t / CAM_PERIOD) + deg_to_rad(-25.0)
	var pos := Vector3(sin(a) * CAM_DIST, CAM_HEIGHT + 0.15 * sin(TAU * _t / (CAM_PERIOD * 0.7)), cos(a) * CAM_DIST)
	_cam.look_at_from_position(pos, Vector3(0, 0.45, 0))
	_cam.h_offset = FRAME_SHIFT
	_cam.v_offset = FRAME_LIFT
