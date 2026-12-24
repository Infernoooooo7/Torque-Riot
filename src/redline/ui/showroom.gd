class_name RedlineShowroom
extends SubViewportContainer
## The REDLINE hub's 3D scene: the car on a polished floor in a dark hall. The camera drifts round it;
## dragging turns it by hand, and each tab asks for its own angle and place on the screen. The floor's
## reflection is a second, mirrored car (Mobile has no screen-space reflections) lit by mirrored lights.

const ORBIT_DEG_PER_S := 5.0
const DRAG_DEG_PER_UNIT := 0.32
const DRAG_PITCH_PER_UNIT := 0.12
const PITCH_MIN := 4.0
const PITCH_MAX := 38.0
const HANDS_OFF_S := 2.5  ## after a drag, before the slow orbit goes on
const SPIN_DAMP := 3.0
const EASE := 4.0  ## how fast the camera glides to a new angle
const CAR_LENGTH := 4.6
const LOOK_AT := Vector3(0, 0.62, 0)
const FOV := 30.0
const SKY_TURN := 0.09  ## rad/s: the lights gliding over the paint
const MIRROR_LAYER := 2
const WALL_RADIUS := 13.0
const WALL_HEIGHT := 7.5
const NUMBER := 6
## Lights: [kind, position, colour, energy, range / angle]
const LIGHTS: Array = [
	[Vector3(-3.5, 5.0, -4.0), Color(1.0, 0.96, 0.9), 8.0, 38.0], [Vector3(4.5, 3.6, 3.5), Color(0.65, 0.78, 1.0), 5.0, 40.0],
	[Vector3(-4.8, 1.4, 3.6), Color(1.0, 0.13, 0.17), 5.0, 42.0], [Vector3(0.0, 6.0, 0.5), Color(1, 1, 1), 3.0, 45.0]]

var yaw: float = -38.0  ## deg, where the camera stands
var pitch: float = 10.0
var distance: float = 8.6
var shift: Vector2 = Vector2.ZERO  ## where the car sits: -1..1 of half the screen from its centre
var car_id: String = ""

var _want_pitch: float = 10.0
var _want_distance: float = 8.6
var _want_shift: Vector2 = Vector2.ZERO
var _yaw_goal: float = NAN  ## a tab's angle, while gliding there
var _spin: float = 0.0
var _hands: float = 0.0
var _cam: Camera3D
var _env: Environment
var _cars: Array[KartVisual] = []  ## the car and its mirror image
var _pop: float = 0.0

func _init() -> void:
	name = "Showroom"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # moved every drawn frame
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	add_child(vp)
	GraphicsSettings.tune_menu_view(vp)
	_build_environment(vp)
	_build_hall(vp)
	for l: Array in LIGHTS:
		_spot(vp, l, 1, false)
		_spot(vp, l, MIRROR_LAYER, true)
	for i in 2:
		var pivot := Node3D.new()
		pivot.name = "Car" if i == 0 else "Mirror"
		pivot.scale.y = 1.0 if i == 0 else -1.0
		vp.add_child(pivot)
		var v := RedlineCarVisual.new()
		pivot.add_child(v)
		v.setup_preview()
		_cars.append(v)
	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.cull_mask = 1 | (1 << (MIRROR_LAYER - 1))
	vp.add_child(_cam)
	_cam.current = true
	_place_camera()

## The visual on the floor (tests, sounds).
func car() -> KartVisual:
	return _cars[0]

func mirror() -> KartVisual:
	return _cars[1]

func environment() -> Environment:
	return _env

## The camera exactly here (the start-up show runs its own shots); the slow orbit stops.
func shot(from: Vector3, at: Vector3, fov: float) -> void:
	set_process(false)
	_cam.h_offset = 0.0
	_cam.v_offset = 0.0
	_cam.fov = fov
	_cam.look_at_from_position(from, at)

## Show a car: {"car", "paint", "levels"} and the livery.
func set_look(look: Dictionary) -> void:
	var l := RedlineCars.sanitize_look(look)
	var spec := RedlineCars.car(l["car"])
	var new_car: bool = car_id != l["car"]
	for v in _cars:
		if new_car:
			var full := Prefs.look()
			full[RedlineCars.LOOK_KEY] = l
			full["car"] = spec.order
			v.apply_look(full, NUMBER)
			_fit(v)
		if v.has_method(&"set_paint"):
			v.call(&"set_style", l)
			v.call(&"set_paint", Color.html(l["paint"]))
		else:
			v.set_body_color(Color.html(l["paint"]))
		if v.has_method(&"set_upgrades"):
			v.call(&"set_upgrades", l["levels"])
	for mi: Node in _cars[1].find_children("*", "VisualInstance3D", true, false):
		(mi as VisualInstance3D).layers = 1 << (MIRROR_LAYER - 1)
		if mi is Decal:
			(mi as Decal).visible = false
	car_id = l["car"]
	if new_car:
		_pop = 1.0

## The kart-battle stand-in is shorter than a real car: bring it to size so the framing holds.
func _fit(v: KartVisual) -> void:
	if v.has_method(&"body_aabb"):
		return
	var box := AABB()
	for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var n: Node = mi
		while n != v:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		box = box.merge(t * mi.get_aabb())
	if box.size.z > 0.1:
		v.scale = Vector3.ONE * (CAR_LENGTH / box.size.z)

# ------------------------------------------------------------------ camera

## Glide to an angle and place. `p_yaw` NAN keeps the current one.
func frame(p_yaw: float, p_pitch: float, p_distance: float, p_shift: Vector2) -> void:
	_yaw_goal = p_yaw if is_nan(p_yaw) else yaw + wrapf(p_yaw - yaw, -180.0, 180.0)
	_want_pitch = p_pitch
	_want_distance = p_distance
	_want_shift = p_shift
	if Prefs.reduced_motion():
		_settle()

func _settle() -> void:
	if not is_nan(_yaw_goal):
		yaw = _yaw_goal
		_yaw_goal = NAN
	pitch = _want_pitch
	distance = _want_distance
	shift = _want_shift

func drag(by: Vector2) -> void:
	_yaw_goal = NAN
	yaw -= by.x * DRAG_DEG_PER_UNIT
	_spin = -by.x * DRAG_DEG_PER_UNIT / maxf(get_process_delta_time(), 0.001) * 0.25
	pitch = clampf(pitch + by.y * DRAG_PITCH_PER_UNIT, PITCH_MIN, PITCH_MAX)
	_want_pitch = pitch
	_hands = HANDS_OFF_S

func _process(delta: float) -> void:
	var k := 1.0 - exp(-EASE * delta)
	if not is_nan(_yaw_goal):
		yaw = lerpf(yaw, _yaw_goal, k)
		if absf(yaw - _yaw_goal) < 0.3:
			_yaw_goal = NAN
	elif _hands > 0.0:
		_hands -= delta
		yaw += _spin * delta
		_spin *= exp(-SPIN_DAMP * delta)
	elif not Prefs.reduced_motion():
		yaw += ORBIT_DEG_PER_S * delta
	pitch = lerpf(pitch, _want_pitch, k)
	distance = lerpf(distance, _want_distance, k)
	shift = shift.lerp(_want_shift, k)
	_env.sky_rotation.y = fposmod(_env.sky_rotation.y + SKY_TURN * delta, TAU)
	_pop = maxf(0.0, _pop - delta * 3.0)
	_place_camera()

func _place_camera() -> void:
	var a := deg_to_rad(yaw)
	var p := deg_to_rad(pitch)
	var d := distance * (1.0 + 0.06 * _pop * _pop)
	var pos := LOOK_AT + Vector3(sin(a) * cos(p), sin(p), -cos(a) * cos(p)) * d  # yaw 0 = in front of the nose
	_cam.look_at_from_position(pos, LOOK_AT)
	var half_h := tan(deg_to_rad(FOV) * 0.5) * d
	var aspect := size.x / maxf(1.0, size.y)
	_cam.h_offset = -shift.x * half_h * aspect
	_cam.v_offset = shift.y * half_h

# ------------------------------------------------------------------ the set

func _build_environment(vp: SubViewport) -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.004, 0.004, 0.007)
	var sky := Sky.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/redline/ui/studio_sky.gdshader")
	sky.sky_material = mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.55
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.0
	_env.glow_enabled = true
	_env.glow_intensity = 0.4
	_env.glow_bloom = 0.0
	_env.glow_hdr_threshold = 1.4  # lamps and light strips glow, paint never does
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.08
	_env.adjustment_saturation = 1.12
	var we := WorldEnvironment.new()
	we.environment = _env
	vp.add_child(we)

func _build_hall(vp: SubViewport) -> void:
	var wall_mat := ShaderMaterial.new()
	wall_mat.shader = preload("res://src/redline/ui/showroom_wall.gdshader")
	var tube := CylinderMesh.new()
	tube.top_radius = WALL_RADIUS
	tube.bottom_radius = WALL_RADIUS
	tube.height = WALL_HEIGHT
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 48
	tube.rings = 0
	tube.material = wall_mat
	for up: float in [1.0, -1.0]:  # and its reflection
		var wall := MeshInstance3D.new()
		wall.mesh = tube
		wall.scale.y = up
		wall.position.y = up * WALL_HEIGHT * 0.5
		wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vp.add_child(wall)
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "Floor"
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * WALL_RADIUS * 2.0
	var fm := ShaderMaterial.new()
	fm.shader = preload("res://src/redline/ui/showroom_floor.gdshader")
	plane.material = fm
	floor_mi.mesh = plane
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(floor_mi)

func _spot(vp: SubViewport, l: Array, layer: int, mirrored: bool) -> void:
	var s := SpotLight3D.new()
	var pos: Vector3 = l[0]
	if mirrored:
		pos.y = -pos.y
	s.light_color = l[1]
	s.light_energy = l[2]
	s.spot_range = 14.0
	s.spot_angle = l[3]
	s.spot_angle_attenuation = 0.6
	s.light_cull_mask = 1 << (layer - 1)
	vp.add_child(s)
	s.look_at_from_position(pos, Vector3(0, -0.4 if mirrored else 0.4, 0), Vector3.FORWARD if absf(pos.x) < 0.1 else Vector3.UP)
