class_name RedlineCamera
extends KartCamera
## REDLINE's chase camera: low and close behind a full-size car. Speed and nitro widen the lens,
## power leaves the camera behind and brakes bring it in, a drift turns the car in the frame (the view
## follows the travel, not the nose) and leans the horizon, the view looks into the corner and follows
## the road up and down. Settings: screen shake scales the shake, Reduced motion calms the rest.

const H: RedlineHandling = RedlineCar.HANDLING

var _pull: float = 0.0
var _pitch_now: float = 0.0
var _roll: float = 0.0
var _dip: float = 0.0  ## landing spring
var _dip_speed: float = 0.0
var _time: float = 0.0
var _landed_on: RedlineCar

func follow(kart: Kart) -> void:
	if _landed_on != null and is_instance_valid(_landed_on):
		_landed_on.landed.disconnect(_on_landed)
	_landed_on = kart as RedlineCar
	if _landed_on != null:
		_landed_on.landed.connect(_on_landed)
	super.follow(kart)

func _on_landed(speed: float) -> void:
	_dip_speed -= minf(H.cam_land_dip_max, speed * H.cam_land_dip) * sqrt(H.cam_spring) * _calm()

func set_view(v: String) -> void:
	super.set_view(v)
	if target != null and view != "tv":
		_arm.spring_length = _arm_length()

func _calm() -> float:
	return H.cam_reduced if Prefs.reduced_motion() else 1.0

func _arm_length() -> float:
	if view == "hood":
		return 0.0
	var far := view == "far"
	return Vector2(H.cam_far_distance if far else H.cam_distance, H.cam_far_rise if far else H.cam_rise).length()

func _fov_base() -> float:
	return H.cam_fov + (H.cam_fov_hood if view == "hood" else 0.0)

func _car_forward() -> Vector3:
	return -(target as RedlineCar).body_basis().z

func _pivot_position() -> Vector3:
	var car := target as RedlineCar
	if view == "hood":
		if car.visual.has_method("hood_cam"):
			var at: Variant = car.visual.call("hood_cam")
			if at is Node3D:
				return _hood_side((at as Node3D).global_position)
			if at is Vector3:
				return _hood_side(car.visual.global_transform * (at as Vector3))
		return car.visual.global_transform * hood_point(car.visual.car_index, car.tuning, car.get_input().look_back)
	return car.get_kart_position() + car.visual_up() * H.cam_look_height + Vector3.UP * _dip

## Looking back from the bonnet view: the same spot mirrored to the tail.
func _hood_side(p: Vector3) -> Vector3:
	if not target.get_input().look_back:
		return p
	var f := _car_forward()
	return p - f * 2.0 * (p - target.get_kart_position()).dot(f)

var _glance: Kart
var _glance_left: float = 0.0

func _desired_yaw() -> float:
	var car := target as RedlineCar
	var yaw := car.heading
	if view != "hood":
		yaw -= car.slip * H.cam_travel  # towards the travel: the car shows its flank in a slide
		var corner := deg_to_rad(H.cam_corner_max)
		yaw += clampf(car.yaw_rate * H.cam_corner, -corner, corner) * _calm()
	if _glance_left > 0.0 and is_instance_valid(_glance):
		var to := _glance.get_kart_position() - car.get_kart_position()
		var most := deg_to_rad(H.cam_glance_deg)
		yaw += clampf(angle_difference(yaw, atan2(-to.x, -to.z)), -most, most) * _calm()
	return yaw + (PI if car.get_input().look_back else 0.0)

## Turn towards a car for a moment (one you just wrecked).
func glance(at: Kart) -> void:
	_glance = at
	_glance_left = H.cam_glance_s

func _pitch() -> float:
	if view == "hood":
		return _pitch_now - deg_to_rad(target.tuning.cam_hood_pitch)
	var far := view == "far"
	return _pitch_now - atan2(H.cam_far_rise if far else H.cam_rise, H.cam_far_distance if far else H.cam_distance)

func _snap() -> void:
	if target != null:
		_pitch_now = asin(clampf(_car_forward().y, -1.0, 1.0))
	super._snap()

func _tv_step() -> void:
	super._tv_step()
	var d := maxf(1.0, global_position.distance_to(target.get_kart_position()))
	_cam.fov = clampf(rad_to_deg(2.0 * atan(H.cam_tv_frame / d)), TV_FOV_MIN, TV_FOV_MAX)

func _physics_process(delta: float) -> void:
	if target == null:
		return
	if view == "tv":
		_cam.position = Vector3.ZERO
		_cam.rotation = Vector3.ZERO
		_cam.h_offset = shake_offset.x
		_cam.v_offset = shake_offset.y
		_tv_step()
		return
	if hold:
		return
	var car := target as RedlineCar
	var calm := _calm()
	var fast := clampf(car.get_speed() / H.cam_fov_speed_at, 0.0, 1.3)
	_time += delta
	_glance_left = maxf(0.0, _glance_left - delta)
	_dip_speed += (-H.cam_spring * _dip - H.cam_damp * _dip_speed) * delta
	_dip += _dip_speed * delta

	# --- position: nailed to the car (a lagging pivot would trail 8 m at 100 m/s); only the arm breathes
	var slope := asin(clampf(_car_forward().y, -1.0, 1.0)) * (-1.0 if car.get_input().look_back else 1.0)
	_pitch_now = lerpf(_pitch_now, slope, 1.0 - exp(-H.cam_pitch_rate * delta))
	global_position = _pivot_position()
	var pull := clampf(car.accel_long * H.cam_pull, -H.cam_pull_max, H.cam_pull_max)
	if car.nitro_active:
		pull += H.cam_nitro_pull
	if car.stunt != 0:  # room to see it turn
		pull += H.cam_stunt_pull
	_pull = lerpf(_pull, pull * calm, 1.0 - exp(-H.cam_pull_rate * delta))
	_arm.spring_length = _arm_length() + (_pull if view != "hood" else 0.0)
	var yaw := _desired_yaw()
	if view == "hood" or car.get_input().look_back:
		_arm.rotation.y = yaw
	else:
		_arm.rotation.y = lerp_angle(_arm.rotation.y, yaw, 1.0 - exp(-H.cam_yaw_rate * delta))
	_arm.rotation.x = _pitch()

	# --- lens
	var bank := asin(clampf(car.body_basis().x.y, -1.0, 1.0))
	var roll := bank * (1.0 if view == "hood" else H.cam_bank) - car.slip * H.cam_roll * calm
	_roll = lerpf(_roll, roll, 1.0 - exp(-H.cam_roll_rate * delta))
	_cam.rotation = Vector3(deg_to_rad(H.cam_look_down) if view != "hood" else 0.0, 0.0, _roll)
	var fov := _fov_base() + (H.cam_fov_speed * fast + (H.cam_fov_nitro if car.nitro_active else 0.0)) * calm
	_cam.fov = lerpf(_cam.fov, fov, 1.0 - exp(-H.cam_fov_rate * delta))
	var shake := Vector2.ZERO
	if not Prefs.reduced_motion() and car.grounded:
		var amp := H.cam_shake * maxf(0.0, fast - H.cam_shake_from) / (1.0 - H.cam_shake_from) * Prefs.shake_scale()
		if car.nitro_active:
			amp *= H.cam_nitro_shake
		var w := _time * TAU * H.cam_shake_hz
		shake = Vector2(sin(w) + sin(w * 1.73 + 1.0), sin(w * 1.31 + 2.0) + sin(w * 2.17)) * 0.5 * amp
	_cam.h_offset = shake_offset.x + shake.x
	_cam.v_offset = shake_offset.y + shake.y
