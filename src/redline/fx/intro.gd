class_name RedlineIntro
extends Node3D
## Before the lights: a short fly-by of the grid with every car's name plate, ending behind your own.
## Any press skips it. The host adds the time in front of its countdown (only where someone watches), so
## the lights always run on the host's clock; a LAN client simply flies until the host counts 3.

const CUT := 0.56  ## share of the fly-by spent along the grid; the rest swings round your car
const CLEAR := 4.6  ## m outside the outermost car
const WALL := 0.7  ## m kept off a barrier
const PLATE_NEAR := 6.0  ## m: a plate closer than this would fill the screen
const LOW := 1.1
const END_UP := 2.0
const LEAD := 9.0  ## m in front of the first car
const FOV_LOW := 40.0
const FOV_END := 62.0
const PLATE_UP := 1.75  ## m over the car
const PLATE_FONT := 60
const PLATE_PIXEL := 0.0052
const PLATE_COLOR := Color(1, 1, 1, 0.95)
const MIN_PRESS_S := 0.25  ## a finger still down from the menu isn't a skip
const FADE_M := 25.0

var session: MatchSession
var fx: RedlineFx
var running: bool = false
var cam: Camera3D
var plates: Dictionary = {}  ## kart_id -> Label3D
var _t: float = 0.0
var _length: float = 0.0
var _front := Vector3.ZERO
var _back := Vector3.ZERO
var _side: float = 6.0  ## m from the grid's middle the camera flies
var _along := Vector3.FORWARD
var _right := Vector3.RIGHT

func setup(p_session: MatchSession, p_fx: RedlineFx) -> void:
	name = "Intro"
	session = p_session
	fx = p_fx
	if wanted():
		if session.is_host:
			(session.mode as RaceMode).countdown_left += fx.TUNING.intro_s
		begin()

func wanted() -> bool:
	var race := session.mode as RaceMode
	return race != null and not race.go and race._last_count <= 0 and fx.camera != null and bool(session.settings.get("redline_intro", true))

## LAN clients: the cars arrive one by one after the scene is up.
func on_car() -> void:
	if running:
		_measure()
	elif cam == null and not session.is_host and wanted():
		begin()

func begin() -> void:
	if session.karts.is_empty():
		return
	if cam == null:
		cam = Camera3D.new()
		cam.top_level = true
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(cam)
	_length = fx.TUNING.intro_s
	_t = 0.0
	_measure()
	running = true
	_fly(0.0)
	cam.current = true
	_hud_hidden(true)

func _hud_hidden(on: bool) -> void:
	var h := session.hud as RedlineHud
	if h != null:
		h.intro_hidden = on

## The grid as a line from its first to its last car.
func _measure() -> void:
	var me: Kart = session.karts.get(session.local_kart_id, session.karts.values()[0])
	_along = me.forward_dir()
	_right = _along.cross(Vector3.UP).normalized()
	var mid := Vector3.ZERO
	for id: int in session.karts:
		mid += (session.karts[id] as Kart).get_kart_position()
	mid /= session.karts.size()
	var lo := INF
	var hi := -INF
	var out := 0.0
	for id: int in session.karts:
		var s := ((session.karts[id] as Kart).get_kart_position() - mid).dot(_along)
		lo = minf(lo, s)
		hi = maxf(hi, s)
		out = maxf(out, ((session.karts[id] as Kart).get_kart_position() - mid).dot(_right))
	_front = mid + _along * (hi + LEAD)
	_back = mid + _along * lo
	_side = out + CLEAR
	var up := Vector3.UP * LOW
	for from: Vector3 in [_front, _back]:  # never through a barrier
		var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from + up, from + up + _right * (_side + WALL), KartCamera.WORLD_MASK))
		if not hit.is_empty():
			_side = minf(_side, from.distance_to((hit["position"] as Vector3) - up) - WALL)

func _process(delta: float) -> void:
	_update_plates()
	if not running:
		return
	var race := session.mode as RaceMode
	_t += delta
	var lights := race.go or (race._last_count > 0 and race._last_count <= int(fx.TUNING.lights_s))
	if lights or session.hud != null and session.hud.pause_menu != null:
		stop()
		return
	_fly(clampf(_t / _length, 0.0, 1.0))

func _fly(f: float) -> void:
	if f < CUT:  # low past the noses, looking back across the cars
		var g := smoothstep(0.0, 1.0, f / CUT)
		var at := _front.lerp(_back, g) + _right * _side + Vector3.UP * lerpf(LOW, LOW * 1.5, g)
		cam.fov = FOV_LOW
		cam.look_at_from_position(at, at - _right * _side - _along * lerpf(9.0, -3.0, g) + Vector3.DOWN * 0.35, Vector3.UP)
		return
	var me: Kart = session.karts.get(session.local_kart_id)
	if me == null:
		return
	var g2 := smoothstep(0.0, 1.0, (f - CUT) / (1.0 - CUT))
	var target := me.get_kart_position() + Vector3.UP * 0.7
	var dir := -_along.rotated(Vector3.UP, lerpf(PI * 0.82, 0.0, g2))  # from the front quarter round to the tail
	cam.fov = lerpf(FOV_LOW, FOV_END, g2)
	cam.look_at_from_position(target + dir * lerpf(5.4, 6.6, g2) + Vector3.UP * lerpf(0.4, END_UP, g2),
		target + _along * lerpf(0.0, 6.0, g2), Vector3.UP)

func stop() -> void:
	if not running:
		return
	running = false
	if fx.camera != null:
		fx.camera.lens().current = true
	_hud_hidden(false)

## Skip: the camera cuts to the car; alone against rivals the lights come at once too.
func skip() -> void:
	if not running:
		return
	stop()
	var race := session.mode as RaceMode
	if session.is_host and Net.state == Net.State.OFFLINE and not race.go:
		race.countdown_left = minf(race.countdown_left, fx.TUNING.lights_s)

func _input(event: InputEvent) -> void:
	if not running or _t < MIN_PRESS_S or event.is_action("pause"):
		return
	if event is InputEventScreenTouch or event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton:
		if event.is_pressed() and not event.is_echo():
			skip()

# ---------------------------------------------------------------- name plates

## Names over the cars: all of them in the fly-by, then rivals near you, fading with distance.
func _update_plates() -> void:
	if session == null or fx.camera == null:
		return
	var from := fx.eye()
	var watching := running or not fx.finish.orbiting
	for id: int in fx.cars:
		var c: RedlineCarFx = fx.cars[id]
		var l: Label3D = plates.get(id)
		if l == null or not is_instance_valid(l):
			l = _plate(id, c)
			plates[id] = l
		var d := c.last_xform.origin.distance_to(from)
		var a := clampf((fx.TUNING.plate_range - d) / FADE_M, 0.0, 1.0) * clampf(d - PLATE_NEAR, 0.0, 1.0)
		if not watching or c.car.disabled or (id == session.local_kart_id and not running):
			a = 0.0
		l.visible = a > 0.02
		if l.visible:
			l.modulate.a = a * PLATE_COLOR.a
			l.outline_modulate.a = a * 0.8

func _plate(id: int, c: RedlineCarFx) -> Label3D:
	var l := Label3D.new()
	l.name = "Plate"
	l.text = str(session.names.get(id, "?"))
	l.font = ThemeDB.get_project_theme().get_font(&"font", &"RaceSmallLabel")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = PLATE_FONT
	l.outline_size = 14
	l.pixel_size = PLATE_PIXEL
	l.modulate = PLATE_COLOR
	l.outline_modulate = Color(0.02, 0.03, 0.05, 0.8)
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.position.y = PLATE_UP
	c.add_child(l)
	return l
