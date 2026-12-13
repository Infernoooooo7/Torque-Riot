class_name KartVisual
extends Node3D
## Visual kart that follows the physics ball: position at the contact point, yaw from heading
## (+ drift offset), up vector slerped to the ground normal. Uses the project's generated scrap
## kart model (assets/models/scrap_kart.glb).

const WHEEL_RADIUS := 0.28
const BODY_COLOR := Color(0.55, 0.5, 0.45)

var _kart: Kart
var _wheels: Array[Node3D] = []
var _front_pivots: Array[Node3D] = []
var _body: Node3D
var _spin_angle: float = 0.0
var _body_mat: StandardMaterial3D

func setup(kart: Kart) -> void:
	_kart = kart
	top_level = true
	_build_placeholder()
	global_transform = Transform3D(Basis(Vector3.UP, kart.heading), kart.get_kart_position())
	reset_physics_interpolation()

## Wreck Echo look: translucent cyan-tinted ghost.
func set_ghost_look(on: bool) -> void:
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).transparency = 0.65 if on else 0.0
	if _headlight != null:
		_headlight.visible = not on

## Team / paint colour for the body panels.
func set_body_color(c: Color) -> void:
	_body_mat.albedo_color = c

## Jump straight to the kart (after a teleport) without interpolating across the map.
func snap_to_kart() -> void:
	global_transform = Transform3D(Basis(Vector3.UP, _kart.heading), _kart.get_kart_position())
	reset_physics_interpolation()

## The rotation the visual is steering towards this tick (exposed for tests).
func target_basis() -> Basis:
	var yaw := _kart.heading + deg_to_rad(_kart.tuning.drift_visual_angle) * -_kart.drift_dir
	if _kart.stun_time > 0.0:
		_spin_angle += deg_to_rad(_kart.tuning.stun_spin_rate) * get_physics_process_delta_time()
		yaw += _spin_angle
	else:
		_spin_angle = 0.0
	var up := _kart.ground_normal if _kart.is_grounded() else Vector3.UP
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := fwd.cross(up)
	if right.length_squared() < 1e-6:
		up = Vector3.UP
		right = fwd.cross(up)
	right = right.normalized()
	var aligned_fwd := up.cross(right).normalized()
	return Basis(right, up, -aligned_fwd).orthonormalized()

func _physics_process(delta: float) -> void:
	if _kart == null:
		return
	var weight := minf(1.0, _kart.tuning.align_speed * delta)
	var b := global_transform.basis.orthonormalized().slerp(target_basis(), weight)
	global_transform = Transform3D(b, _kart.get_kart_position())
	_animate_wheels(delta)

func _animate_wheels(delta: float) -> void:
	var spin := _kart.get_speed() / WHEEL_RADIUS * delta
	for w in _wheels:
		w.rotate_object_local(Vector3.RIGHT, -spin)
	var steer := _kart.get_input().steer * deg_to_rad(25.0)
	for p in _front_pivots:
		p.rotation.y = -steer

const MODEL := preload("res://assets/models/scrap_kart.glb")
const PAINT_DETAIL := "res://assets/textures/rusty_metal_02/rusty_metal_02_1k_"
const PLATE_DEBRIS_LIFE := 2.5  ## s
const WHEEL_NAMES := ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]

var _plates: Array[MeshInstance3D] = []
var _headlight: SpotLight3D

func _build_placeholder() -> void:
	_body = MODEL.instantiate()
	_body.name = "Body"
	add_child(_body)
	# Painted, slightly rusty panels: team/paint colour over the rusty-metal detail maps.
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = BODY_COLOR
	_body_mat.albedo_texture = load(PAINT_DETAIL + "albedo.jpg")
	_body_mat.normal_enabled = true
	_body_mat.normal_texture = load(PAINT_DETAIL + "normal.jpg")
	_body_mat.roughness_texture = load(PAINT_DETAIL + "roughness.jpg")
	_body_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	_body_mat.metallic = 0.45
	_body_mat.uv1_triplanar = true
	_body_mat.uv1_scale = Vector3.ONE * 1.5
	for mi: MeshInstance3D in _body.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var n: String = mi.mesh.surface_get_name(i)
			if n == "paint" or n == "plate":
				mi.set_surface_override_material(i, _body_mat)
		if mi.name.begins_with("HullPlate"):
			_plates.append(mi)
	# Wheels: pivot (steer) -> spinner (roll) -> mesh.
	for wn: String in WHEEL_NAMES:
		var w := _body.find_child(wn, true, false) as Node3D
		if w == null:
			continue
		var pivot := Node3D.new()
		pivot.position = w.position
		_body.add_child(pivot)
		var spinner := Node3D.new()
		pivot.add_child(spinner)
		w.reparent(spinner, false)
		w.position = Vector3.ZERO
		_wheels.append(spinner)
		if wn.contains("F"):
			_front_pivots.append(pivot)
	_headlight = SpotLight3D.new()
	_headlight.name = "Headlight"
	_headlight.position = Vector3(0, 0.66, -0.9)
	_headlight.spot_range = 24.0
	_headlight.spot_angle = 34.0
	_headlight.light_energy = 3.5
	_headlight.light_color = Color(1.0, 0.93, 0.8)
	_body.add_child(_headlight)
	GraphicsSettings.changed.connect(_on_graphics)
	_on_graphics(GraphicsSettings.current)

func _on_graphics(p: GraphicsPreset) -> void:
	if p != null and _headlight != null:
		_headlight.shadow_enabled = p.headlight_shadows and _kart != null and _kart.name == "local"

## Show `count` armour plates; plates that come off fly away as cosmetic debris (client-side only).
func set_plates(count: int, max_plates: int) -> void:
	for i in _plates.size():
		# Glass Hull (1 plate max): one plate shown on each side while alive.
		var should_show := i < count or (max_plates < 2 and count > 0)
		var plate := _plates[i]
		if plate.visible and not should_show:
			_spawn_debris(plate)
		plate.visible = should_show

func _spawn_debris(plate: MeshInstance3D) -> void:
	var rb := RigidBody3D.new()
	rb.collision_layer = 0
	rb.collision_mask = 1
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.05, 0.3, 1.1)
	shape.shape = bs
	rb.add_child(shape)
	var copy := MeshInstance3D.new()
	copy.mesh = plate.mesh
	copy.material_override = _body_mat
	rb.add_child(copy)
	var holder: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	holder.add_child(rb)
	rb.global_transform = plate.global_transform
	var out := (plate.global_position - global_position).normalized()
	rb.linear_velocity = out * 4.0 + Vector3.UP * 4.0
	rb.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	get_tree().create_timer(PLATE_DEBRIS_LIFE).timeout.connect(rb.queue_free)

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	mi.mesh = box
	mi.position = pos
	parent.add_child(mi)
	return mi
