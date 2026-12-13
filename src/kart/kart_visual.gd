class_name KartVisual
extends Node3D
## Visual kart that follows the physics ball: position at the contact point, yaw from heading
## (+ drift offset), up vector slerped to the ground normal. Placeholder ("dummy") geometry until
## the in-house models arrive in M5.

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
	var head := _body.get_node_or_null("Headlight") as SpotLight3D
	if head != null:
		head.visible = not on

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

func _build_placeholder() -> void:
	var body_mat := StandardMaterial3D.new()
	_body_mat = body_mat
	body_mat.albedo_color = BODY_COLOR
	body_mat.metallic = 0.6
	body_mat.roughness = 0.45
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_add_box(_body, Vector3(1.2, 0.35, 1.9), Vector3(0, 0.45, 0), body_mat)
	_add_box(_body, Vector3(0.9, 0.3, 0.7), Vector3(0, 0.75, 0.25), body_mat)  # seat block / engine cover
	var light_mat := StandardMaterial3D.new()
	light_mat.emission_enabled = true
	light_mat.emission = Color(1.0, 0.93, 0.75)
	light_mat.emission_energy_multiplier = 4.0
	var tail_mat := StandardMaterial3D.new()
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(1.0, 0.1, 0.05)
	tail_mat.emission_energy_multiplier = 3.0
	for x in [-0.4, 0.4]:
		_add_box(_body, Vector3(0.22, 0.12, 0.05), Vector3(x, 0.5, -0.96), light_mat)
		_add_box(_body, Vector3(0.22, 0.08, 0.05), Vector3(x, 0.5, 0.96), tail_mat)
	var head := SpotLight3D.new()
	head.name = "Headlight"
	head.position = Vector3(0, 0.55, -1.0)
	head.spot_range = 22.0
	head.spot_angle = 32.0
	head.light_energy = 3.0
	head.light_color = Color(1.0, 0.93, 0.8)
	head.shadow_enabled = false
	_body.add_child(head)
	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.06, 0.06, 0.06)
	tire_mat.roughness = 0.9
	for pos: Vector3 in [Vector3(-0.68, WHEEL_RADIUS, -0.65), Vector3(0.68, WHEEL_RADIUS, -0.65),
			Vector3(-0.68, WHEEL_RADIUS, 0.7), Vector3(0.68, WHEEL_RADIUS, 0.7)]:
		var pivot := Node3D.new()
		pivot.position = pos
		_body.add_child(pivot)
		var wheel := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = WHEEL_RADIUS
		cyl.bottom_radius = WHEEL_RADIUS
		cyl.height = 0.24
		cyl.material = tire_mat
		wheel.mesh = cyl
		wheel.rotation.z = PI * 0.5
		var spinner := Node3D.new()
		pivot.add_child(spinner)
		spinner.add_child(wheel)
		_wheels.append(spinner)
		if pos.z < 0.0:
			_front_pivots.append(pivot)

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	mi.mesh = box
	mi.position = pos
	parent.add_child(mi)
	return mi
