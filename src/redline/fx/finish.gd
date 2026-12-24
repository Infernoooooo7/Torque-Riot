class_name RedlineFinish
extends Node3D
## The player crosses the line: a beat of slow motion (offline only: a LAN race never bends time), a
## camera swinging round the car, then the trackside TV cameras; confetti and fireworks for a podium.
## Local presentation only.

const RAMP := 3.0  ## /s, real time, back to full speed
const PAPER_S := 1.6  ## s the confetti keeps coming, over and ahead of the moving car
const PAPER_EVERY := 0.05
const PAPER_COUNT := 5
const MIN_CLEAR := 4.0  ## m to the car: nearer than this a wall is in the way...
const LIFTS: Array[float] = [0.0, 1.6, 3.4]  ## ...so look over it from this much higher
const PODIUM := 3
const FOV := 48.0
const ARC_FROM := 0.55  ## rad off the tail where the swing starts

var session: MatchSession
var fx: RedlineFx
var orbiting: bool = false
var slow: bool = false
var cam: Camera3D
var _left: float = 0.0
var _slow_left: float = 0.0
var _angle: float = 0.0
var _turn: float = 1.0
var _lift: float = 0.0  ## camera height, eased between lifts
var _paper_left: float = 0.0
var _paper_due: float = 0.0

func setup(p_session: MatchSession, p_fx: RedlineFx) -> void:
	name = "Finish"
	session = p_session
	fx = p_fx
	session.event_applied.connect(_on_event)

func _on_event(kind: String, a: Array) -> void:
	if kind != "race_finish":
		return
	if int(a[1]) == 1 and fx.track() != null:
		fx.track().celebrate()
	if int(a[0]) == session.local_kart_id:
		start(int(a[1]))

func start(place: int) -> void:
	var me := fx.my_car()
	if me == null:
		return
	if place <= PODIUM:
		_paper_left = PAPER_S
		_paper_due = 0.0
		_throw_paper(me, fx.paper.capacity() / 3)
	if fx.budget.slowmo and Net.state == Net.State.OFFLINE:
		slow = true
		_slow_left = fx.TUNING.slowmo_s
		Engine.time_scale = fx.TUNING.slowmo_scale
	if fx.camera == null:
		return
	if cam == null:
		cam = Camera3D.new()
		cam.fov = FOV
		cam.top_level = true
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(cam)
	orbiting = true
	_left = fx.TUNING.orbit_s
	_turn = 1.0  # swing round on the side of the open road, not into the nearer barrier
	if fx.track() != null and me.hint >= 0 and fx.track().path.lateral(me.last_xform.origin, me.hint) > 0.0:
		_turn = -1.0
	_angle = ARC_FROM * _turn
	_lift = 0.0
	_place(me)
	cam.current = true

func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	if slow:
		_slow_left -= real
		if _slow_left <= 0.0:
			Engine.time_scale = move_toward(Engine.time_scale, 1.0, RAMP * real)
			slow = Engine.time_scale < 1.0
	var me := fx.my_car()
	if _paper_left > 0.0 and me != null:
		_paper_left -= delta
		_paper_due -= delta
		if _paper_due <= 0.0:
			_paper_due = PAPER_EVERY
			_throw_paper(me, PAPER_COUNT)
	if not orbiting:
		return
	if me == null:
		_to_tv()
		return
	_angle += fx.TUNING.orbit_speed * _turn * real
	_place(me)
	_left -= real
	if _left <= 0.0:
		_to_tv()

func _throw_paper(me: RedlineCarFx, count: int) -> void:
	var v := me.car.get_velocity()
	fx.confetti_burst(me.last_xform.origin + v * 0.12 + Vector3.UP * 1.8, count, v)

func _place(me: RedlineCarFx) -> void:
	var x := me.car.visual.get_global_transform_interpolated()
	var at := x.origin + Vector3.UP * 0.6
	var dir := Vector3(sin(me.car.heading + _angle), 0.0, cos(me.car.heading + _angle))
	for up in LIFTS:
		var want := at + dir * fx.TUNING.orbit_radius + Vector3.UP * (fx.TUNING.orbit_height + up)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, want, KartCamera.WORLD_MASK))
		if not hit.is_empty():
			want = at + (hit["position"] - at) * 0.9  # stay on this side of the wall
		if hit.is_empty() or want.distance_to(at) >= MIN_CLEAR:
			_lift = lerpf(_lift, want.y - at.y, 0.12) if _lift > 0.0 else want.y - at.y
			want.y = at.y + _lift
			cam.look_at_from_position(want, at, Vector3.UP)
			return

func tv_points() -> PackedVector3Array:
	var t := fx.track()
	if t == null:
		return PackedVector3Array()
	return t.call(&"tv_points") if t.has_method(&"tv_points") else t.tv_camera_points()

## The swing round the car and its slow motion end here (a replay takes over the picture).
func leave() -> void:
	orbiting = false
	_paper_left = 0.0
	if slow:
		slow = false
		Engine.time_scale = 1.0

func _to_tv() -> void:
	orbiting = false
	if fx.camera != null:
		fx.camera.start_tv(tv_points())
		fx.camera.lens().current = true

func _exit_tree() -> void:
	if slow:
		Engine.time_scale = 1.0  # never leave the game in slow motion
