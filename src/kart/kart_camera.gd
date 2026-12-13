class_name KartCamera
extends Node3D
## Third-person chase cam (SPEC §3): spring arm behind/above the kart so it never clips through
## world geometry, speed-based FOV kick, look-back. Follows in _physics_process for determinism.

const WORLD_MASK := 1

var target: Kart
## Hitstop: hold the camera still for a moment (local presentation only).
var hold: bool = false
## Screen shake offset applied to the lens (local presentation only).
var shake_offset: Vector3 = Vector3.ZERO

var _arm: SpringArm3D
var _cam: Camera3D

func _ready() -> void:
	top_level = true
	_arm = SpringArm3D.new()
	_arm.collision_mask = WORLD_MASK
	_arm.margin = 0.2
	var probe := SphereShape3D.new()
	probe.radius = 0.25
	_arm.shape = probe
	add_child(_arm)
	_cam = Camera3D.new()
	_arm.add_child(_cam)
	_cam.current = true

## The actual lens (for lens-space effects such as CameraFx).
func lens() -> Camera3D:
	return _cam

func follow(kart: Kart) -> void:
	target = kart
	_arm.spring_length = kart.tuning.cam_distance
	_cam.fov = kart.tuning.cam_fov_base
	_snap()

func camera() -> Camera3D:
	return _cam

func _snap() -> void:
	if target == null:
		return
	global_position = _pivot_position()
	_arm.rotation = Vector3(_pitch(), _desired_yaw(), 0.0)
	reset_physics_interpolation()

## Look a little ahead of the kart along its motion, so the road ahead fills the screen.
func _pivot_position() -> Vector3:
	var t := target.tuning
	var v := target.get_velocity()
	v.y = 0.0
	var ahead := v * t.cam_look_ahead_s
	if ahead.length() > t.cam_look_ahead_max:
		ahead = ahead.normalized() * t.cam_look_ahead_max
	return target.get_kart_position() + Vector3.UP * t.cam_look_height + ahead

## Follow the direction of travel (blended with the heading at low speed), so drifts don't swing
## the camera around with the kart's nose.
func _desired_yaw() -> float:
	var t := target.tuning
	var yaw := target.heading
	var v := target.get_velocity()
	v.y = 0.0
	if v.length() > t.cam_velocity_follow_speed and target.get_speed() > 0.0:
		var travel := atan2(-v.x, -v.z)
		yaw = lerp_angle(yaw, travel, t.cam_velocity_follow)
	if target.get_input().look_back:
		yaw += PI
	return yaw

func _pitch() -> float:
	var t := target.tuning
	return -atan2(t.cam_height - t.cam_look_height, t.cam_distance)

func _physics_process(delta: float) -> void:
	if target == null:
		return
	var t := target.tuning
	_cam.h_offset = shake_offset.x
	_cam.v_offset = shake_offset.y
	if hold:
		return
	var w := minf(1.0, t.cam_follow_rate * delta)
	var wy := minf(1.0, t.cam_yaw_rate * delta)
	global_position = global_position.lerp(_pivot_position(), w)
	var yaw := _desired_yaw()
	if target.get_input().look_back:
		_arm.rotation.y = yaw  # instant flip, no swing through the kart
	else:
		_arm.rotation.y = lerp_angle(_arm.rotation.y, yaw, wy)
	_arm.rotation.x = _pitch()
	var speed_ratio := clampf(target.get_speed() / t.max_speed, 0.0, 1.5)
	_cam.fov = lerpf(_cam.fov, t.cam_fov_base + t.cam_fov_kick * speed_ratio, w)
