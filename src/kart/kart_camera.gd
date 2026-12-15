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

const VIEWS: PackedStringArray = ["chase", "far", "hood"]  ## 1.0.15, Settings > Controls > Camera
var view: String = "chase"  ## or "tv" for the victory lap (1.0.22)
var tv_points := PackedVector3Array()
var _tv_i: int = -1
const TV_FRAME := 3.0  ## m kept around the car by the zoom
const TV_SWITCH := 12.0  ## m: cut to another camera once it's this much nearer the car
const TV_FOV_MIN := 8.0
const TV_FOV_MAX := 55.0

## The race is over for you: trackside TV cameras film your car (1.0.22).
func start_tv(points: PackedVector3Array) -> void:
	if points.is_empty() or target == null:
		return
	tv_points = points
	view = "tv"
	_arm.spring_length = 0.0
	_tv_i = -1
	_tv_step()

func _tv_step() -> void:
	var car := target.get_kart_position() + Vector3.UP * 0.5
	var best := 0
	for i in tv_points.size():
		if tv_points[i].distance_to(car) < tv_points[best].distance_to(car):
			best = i
	if _tv_i < 0 or tv_points[best].distance_to(car) + TV_SWITCH < tv_points[_tv_i].distance_to(car):
		_tv_i = best  # a cut, not a pan
		global_position = tv_points[_tv_i]
		reset_physics_interpolation()
	var dir := car - global_position
	_arm.rotation = Vector3(atan2(dir.y, Vector2(dir.x, dir.z).length()), atan2(-dir.x, -dir.z), 0.0)
	_cam.fov = clampf(rad_to_deg(2.0 * atan(TV_FRAME / maxf(dir.length(), 1.0))), TV_FOV_MIN, TV_FOV_MAX)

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
	if not Prefs.changed.is_connected(_on_pref):
		Prefs.changed.connect(_on_pref)
	set_view(str(Prefs.get_value("access", "camera_view")))

## Switch view: chase, far (chase from further back and higher) or hood (on the bonnet).
func set_view(v: String) -> void:
	view = v if VIEWS.has(v) else VIEWS[0]
	if target == null:
		return
	var t := target.tuning
	_arm.spring_length = t.cam_far_distance if view == "far" else (0.0 if view == "hood" else t.cam_distance)
	_cam.fov = _fov_base()
	_snap()

func _fov_base() -> float:
	return target.tuning.cam_hood_fov if view == "hood" else target.tuning.cam_fov_base

func _on_pref(section: String, key: String) -> void:
	if section == "access" and key == "camera_view" and view != "tv":
		set_view(str(Prefs.get_value("access", "camera_view")))

## C / gamepad Back: next view (saved, so the next match starts in it too).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera"):
		Prefs.set_value("access", "camera_view", VIEWS[(VIEWS.find(view) + 1) % VIEWS.size()])

func camera() -> Camera3D:
	return _cam

func _snap() -> void:
	if target == null:
		return
	global_position = _pivot_position()
	_arm.rotation = Vector3(_pitch(), _desired_yaw(), 0.0)
	reset_physics_interpolation()

## Where the hood view sits on a car (car-local): above and a little behind the bonnet point, so the
## bonnet shows at the bottom of the screen; mirrored to the tail when looking back.
static func hood_point(car: int, t: KartTuning, back: bool) -> Vector3:
	var hood: Vector3 = Prefs.GARAGE.CARS.hoods[maxi(0, car)]
	var p := hood + Vector3(0.0, t.cam_hood_up, t.cam_hood_back)
	if back:
		p.z = -p.z
	return p

## Look a little ahead of the kart along its motion, so the road ahead fills the screen. The hood view
## sits on the bonnet (the tail when looking back), moving with the body.
func _pivot_position() -> Vector3:
	var t := target.tuning
	if view == "hood":
		return target.visual.global_transform * hood_point(target.visual.car_index, t, target.get_input().look_back)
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
	if view == "hood":
		return yaw + (PI if target.get_input().look_back else 0.0)  # fixed to the car: you see the slide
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
	if view == "hood":
		return -deg_to_rad(t.cam_hood_pitch)
	if view == "far":
		return -atan2(t.cam_far_height - t.cam_look_height, t.cam_far_distance)
	return -atan2(t.cam_height - t.cam_look_height, t.cam_distance)

func _physics_process(delta: float) -> void:
	if target == null:
		return
	var t := target.tuning
	_cam.h_offset = shake_offset.x
	_cam.v_offset = shake_offset.y
	if view == "tv":
		_tv_step()
		return
	if hold:
		return
	var w := minf(1.0, t.cam_follow_rate * delta)
	var wy := minf(1.0, t.cam_yaw_rate * delta)
	if view == "hood":
		w = 1.0  # bolted to the car
		wy = 1.0
	global_position = global_position.lerp(_pivot_position(), w)
	var yaw := _desired_yaw()
	if target.get_input().look_back:
		_arm.rotation.y = yaw  # instant flip, no swing through the kart
	else:
		_arm.rotation.y = lerp_angle(_arm.rotation.y, yaw, wy)
	_arm.rotation.x = _pitch()
	var speed_ratio := clampf(target.get_speed() / t.max_speed, 0.0, 1.5)
	_cam.fov = lerpf(_cam.fov, _fov_base() + t.cam_fov_kick * speed_ratio, minf(1.0, t.cam_follow_rate * delta))
