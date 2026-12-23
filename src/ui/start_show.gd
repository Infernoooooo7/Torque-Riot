class_name StartShow
extends Control
## The start-up show (2.2): lamps flick on in the dark, the lights come up on a hypercar revving in the
## hall, it launches past the camera, and TORQUE and RIOT slam together in a shower of sparks. Then the
## two games slide in from the sides. Once per start; a tap skips it. Reduced motion: the name, still.

signal parting  ## the games slide in now
signal finished

const SOUND := preload("res://assets/audio/startup.ogg")
const CAR := {"car": "tyrfing_vmax", "paint": "e0350f", "levels": {}}
const HOT := Color(1.0, 0.42, 0.1)
const COLD := Color(1.0, 0.12, 0.16)
const LAMP := Color(0.86, 0.93, 1.0)
const NAME_SIZE := 0.27  ## of the height
const DRIVE_OUT := 15.0  ## m past the camera
const LAMP_SIZE := 1.4
const FLAME_SIZE := 2.4
const FLAME := Color(0.55, 0.75, 1.0)
const POPS: Array[float] = [1.52, 1.62, 1.7, 1.77]  ## as in tools/audio/startup.py
const SKY_TURN := 0.8  ## rad/s: the hall's lights run over the paint
## Start, camera from/to, looking at from/to, field of view. The nose points to -Z.
const SHOTS: Array = [
	[0.0, Vector3(1.9, 0.5, -4.3), Vector3(1.5, 0.45, -3.9), Vector3(0.3, 0.6, -1.7), Vector3(0.3, 0.6, -1.7), 34.0],
	[1.0, Vector3(3.4, 0.5, -2.4), Vector3(3.3, 0.75, 0.4), Vector3(0.6, 0.55, -1.2), Vector3(0.6, 0.6, 0.7), 40.0],
	[1.48, Vector3(-1.9, 0.6, 4.7), Vector3(-1.2, 0.5, 4.2), Vector3(0, 0.55, 1.6), Vector3(0, 0.55, 1.6), 42.0],
	[1.9, Vector3(1.6, 0.42, -6.3), Vector3(1.5, 0.36, -5.9), Vector3(0, 0.7, 0), Vector3(0.1, 0.65, -1.0), 40.0]]
const STREAKS := 46
const WARM_FRAMES := 4  ## drawn fully lit under black first, so the phone builds its shaders before the show

static var follow_sound: bool = true  ## renders turn it off: they run slower than the sound
static var due: bool = false  ## set by Main: the next launch page opens with the show

var time: float = 0.0
var hall: RedlineShowroom
var _lights: Array[SpotLight3D] = []
var _full: PackedFloat32Array = []
var _lamps: Array[MeshInstance3D] = []
var _flames: Array[MeshInstance3D] = []
var _ambient: float = 0.55
var _sparks: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _voice: AudioStreamPlayer
var _hit: bool = false
var _parted: bool = false
var _warm: int = WARM_FRAMES
var _still: bool = false
var _r: UiMotion

func _init() -> void:
	name = "StartShow"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.seed = 22

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_r = UiMotion.rules()
	_still = Prefs.reduced_motion()
	if _still:
		time = _r.show_s - _r.show_s_reduced
		_hit = true
		return
	hall = RedlineShowroom.new()
	hall.show_behind_parent = true
	hall.mouse_filter = Control.MOUSE_FILTER_IGNORE  # a tap skips the show
	add_child(hall)
	hall.set_look(CAR)
	for s: SpotLight3D in hall.find_children("*", "SpotLight3D", true, false):
		_lights.append(s)
		_full.append(s.light_energy)
	_ambient = hall.environment().ambient_light_energy
	_add_lamps()
	_voice = AudioStreamPlayer.new()
	_voice.stream = SOUND
	_voice.bus = &"SFX"
	add_child(_voice)
	_stage(_r.launch_at)

func _add_lamps() -> void:
	for car: Node in [hall.car(), hall.mirror()]:
		for p: Node3D in _points(car, &"headlight_points"):
			_lamps.append(_glow(p, LAMP_SIZE, Vector2.ONE))
			_lamps.append(_glow(p, LAMP_SIZE * 2.6, Vector2(1.0, 0.05)))  # the lens smears it sideways
		for p: Node3D in _points(car, &"exhaust_points"):
			_flames.append(_glow(p, FLAME_SIZE, Vector2.ONE))

func _points(car: Node, method: StringName) -> Array:
	return car.call(method) if car.has_method(method) else []

func _glow(at: Node3D, wide: float, shape: Vector2) -> MeshInstance3D:
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.gradient = Gradient.new()
	g.gradient.offsets = PackedFloat32Array([0.0, 0.06, 0.14, 0.26, 0.42, 0.62, 1.0])
	g.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.045), Color(1, 1, 1, 0.012), Color(1, 1, 1, 0)])
	var m := StandardMaterial3D.new()
	m.albedo_texture = g
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.no_depth_test = true
	m.disable_fog = true
	var q := QuadMesh.new()
	q.size = shape * wide
	var n := MeshInstance3D.new()
	n.mesh = q
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.add_child(n)
	return n

func _light(glow: MeshInstance3D, tone: Color, bright: float, big: float = 1.0) -> void:
	glow.visible = bright > 0.01
	(glow.material_override as StandardMaterial3D).albedo_color = Color(tone, bright)
	glow.scale = Vector3.ONE * big

func skip() -> void:
	if _voice != null and time < _r.part_at:
		create_tween().tween_property(_voice, "volume_db", -40.0, 0.35)
	time = maxf(time, _r.part_at)
	_hit = true

func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed():
		accept_event()
		skip()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed() and (event is InputEventKey or event is InputEventJoypadButton):
		get_viewport().set_input_as_handled()
		skip()

func _process(delta: float) -> void:
	if _warm > 0 and hall != null:
		_warm -= 1
		if _warm == 0:
			_voice.play()
			_stage(0.0)
		queue_redraw()
		return
	time += minf(delta, 0.05)  # a slow first frame doesn't eat the show
	if follow_sound and _voice != null and _voice.playing and time < _r.part_at:
		var heard := _voice.get_playback_position() + AudioServer.get_time_since_last_mix()
		if absf(heard - time) > 0.12 and heard < _r.part_at:
			time = maxf(time, heard)
	if hall != null:
		_stage(time)
	if time >= _r.hit_at and not _hit:
		_hit = true
		_burst()
		Prefs.vibrate(60)
	for s in _sparks:
		s["v"] = (s["v"] as Vector2) * exp(-1.6 * delta) + Vector2(0, 900.0) * delta
		s["p"] = (s["p"] as Vector2) + (s["v"] as Vector2) * delta
		s["life"] = float(s["life"]) - delta
	if time >= _r.part_at and not _parted:
		_parted = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		parting.emit()
	if time >= _r.show_s:
		finished.emit()
		queue_free()
		return
	queue_redraw()

## The hall at a moment: lamps, lights, camera, the car on its way.
func _stage(at: float) -> void:
	var lamps := 0.0
	if at > _r.lamps_at:  # on, off, on: they strike like real ones
		var k := at - _r.lamps_at
		lamps = 1.0 if k > 0.14 or k < 0.05 else 0.15
	var up := smoothstep(_r.reveal_at, _r.reveal_at + 0.9, at)
	for i in _lights.size():
		var turn := smoothstep(0.0, 1.0, clampf((at - _r.reveal_at) / 0.9 * 2.0 - (i / 2) * 0.35, 0.0, 1.0))
		_lights[i].light_energy = _full[i] * turn
	hall.environment().ambient_light_energy = _ambient * up * up
	hall.environment().background_energy_multiplier = up
	var gone := clampf((at - _r.launch_at) / (_r.hit_at - _r.launch_at), 0.0, 1.0)
	var out := DRIVE_OUT * pow(gone, 2.4)
	for car: Node3D in [hall.car(), hall.mirror()]:
		(car.get_parent() as Node3D).position.z = -out
	var behind := at >= float(SHOTS[2][0]) and at < float(SHOTS[3][0])
	for l in _lamps:
		_light(l, LAMP, 0.0 if behind else lamps * (0.8 + 0.2 * gone), 1.0 + gone * 1.6 + maxf(0.0, 0.5 - absf(at - _r.lamps_at - 0.2)))
	var flame := 0.0
	for p in POPS:
		if at >= p:
			flame = maxf(flame, exp(-(at - p) * 16.0))
	for f in _flames:
		_light(f, HOT.lerp(FLAME, flame), minf(1.0, flame * 1.6) if behind else 0.0, 0.5 + flame)
	hall.environment().sky_rotation.y = at * SKY_TURN
	_shoot(at)
	hall.visible = at < _r.hit_at

## Four quick shots, each still moving, shaking with the engine.
func _shoot(at: float) -> void:
	var i := 0
	while i + 1 < SHOTS.size() and at >= float(SHOTS[i + 1][0]):
		i += 1
	var from: float = SHOTS[i][0]
	var to: float = SHOTS[i + 1][0] if i + 1 < SHOTS.size() else _r.hit_at
	var k := clampf((at - from) / (to - from), 0.0, 1.0)
	var rev := smoothstep(1.3, 1.5, at) * 0.4 + smoothstep(1.85, 2.05, at) * 0.6
	var buzz := Vector3(sin(at * 131.0), sin(at * 173.0), 0.0) * 0.006 * rev
	hall.shot((SHOTS[i][1] as Vector3).lerp(SHOTS[i][2], k) + buzz, (SHOTS[i][3] as Vector3).lerp(SHOTS[i][4], k) + buzz, SHOTS[i][5])

func _burst() -> void:
	var c := size * 0.5
	for i in _r.sparks:
		var a := _rng.randf_range(0.0, TAU)
		var v := _rng.randf_range(250.0, 1500.0)
		_sparks.append({"p": c + Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-70, 70)), "v": Vector2(cos(a) * v, sin(a) * v * 0.7 - 200.0),
			"life": _rng.randf_range(0.35, 1.1), "c": HOT.lerp(Color(1, 0.9, 0.6), _rng.randf())})

# ------------------------------------------------------------------ the picture on top

func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	var part := smoothstep(_r.part_at, _r.show_s, time)
	if hall == null or not hall.visible or _warm > 0:
		draw_rect(box, Color(0.012, 0.012, 0.02, 1.0 - part))
	var gone := clampf((time - _r.launch_at) / (_r.hit_at - _r.launch_at), 0.0, 1.0)
	if not _still and gone > 0.0 and time < _r.hit_at:
		_streaks(gone)
	if time < _r.hit_at - 0.13:
		return
	var since := time - _r.hit_at
	var meet := clampf((since + 0.13) / 0.13, 0.0, 1.0)
	meet = meet * meet
	var shake := Vector2.ZERO
	if since > 0.0 and not _still:
		var a := _r.shake * exp(-since * 7.0)
		shake = Vector2(sin(since * 91.0), cos(since * 77.0)) * a
		_ring(since)
	_name(meet, shake, part)
	for s in _sparks:
		if float(s["life"]) > 0.0:
			var p: Vector2 = s["p"]
			var v: Vector2 = s["v"]
			draw_line(p, p - v * 0.028, Color(s["c"] as Color, clampf(float(s["life"]) * 2.5, 0.0, 1.0)), 2.5)
	if since > 0.0 and since < 0.4 and not _still:
		draw_rect(box, Color(1.0, 0.93, 0.85, 0.85 * (1.0 - since / 0.4) * (1.0 - since / 0.4)))

func _streaks(gone: float) -> void:
	var c := size * Vector2(0.5, 0.52)
	var reach := size.length()
	for i in STREAKS:
		var a := TAU * i / STREAKS + sin(i * 12.9) * 0.4
		var d := fposmod(sin(i * 78.2) * 43.7 + time * 3.2, 1.0)
		var from := lerpf(0.2, 0.75, d) * reach
		var dir := Vector2(cos(a), sin(a))
		var tone := HOT if i % 3 == 0 else (COLD if i % 3 == 1 else Color.WHITE)
		draw_line(c + dir * from, c + dir * (from + reach * 0.22 * gone), Color(tone, 0.5 * gone * d), 2.0 + 3.0 * d)

func _ring(since: float) -> void:
	var k := since / 0.75
	if k >= 1.0:
		return
	var r := size.x * 0.62 * (1.0 - pow(1.0 - k, 3.0))
	draw_arc(size * 0.5, r, 0.0, TAU, 72, Color(HOT, 0.8 * (1.0 - k)), 14.0 * (1.0 - k) + 1.0, true)
	draw_arc(size * 0.5, r * 0.8, 0.0, TAU, 72, Color(1, 1, 1, 0.35 * (1.0 - k)), 3.0, true)

## TORQUE from the left, RIOT from the right, one cut between them.
func _name(meet: float, shake: Vector2, part: float) -> void:
	var font := get_theme_font("font", "TitleLabel")
	var px := int(size.y * NAME_SIZE)
	var w := [font.get_string_size("TORQUE", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, font.get_string_size("RIOT", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x]
	var gap := px * 0.24
	var total: float = w[0] + gap + w[1]
	var fit := minf(1.0, size.x * 0.86 / total) * (1.0 - part * 0.35)
	var y := size.y * 0.5 + font.get_ascent(px) * 0.36 * fit - part * size.y * 0.36
	var x := (size.x - total * fit) * 0.5
	var far := size.x * 0.9 * (1.0 - meet)
	var a := (1.0 - part) * (1.0 if not _still else smoothstep(0.0, 0.3, time - _r.show_s + _r.show_s_reduced))
	var glint := (time - _r.hit_at - 0.25) / 0.6
	for i in 2:
		var at := Vector2(x + (0.0 if i == 0 else (w[0] + gap) * fit) + (-far if i == 0 else far), y) + shake
		var word: String = ["TORQUE", "RIOT"][i]
		var split := (1.0 - meet) * 60.0 + shake.length() * 0.6 + 2.0
		for ghost: Array in [[-split, Color(COLD, 0.55 * a)], [split, Color(0.2, 0.75, 1.0, 0.4 * a)], [0.0, Color(1, 1, 1, a) if i == 0 else Color(HOT, a)]]:
			draw_set_transform(at + Vector2(float(ghost[0]), 0), 0.0, Vector2.ONE * fit)
			draw_string(font, Vector2.ZERO, word, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ghost[1])
	draw_set_transform(Vector2.ZERO)
	if glint > 0.0 and glint < 1.0 and not _still:  # a light runs along the steel
		var gx := lerpf(x - 60.0, x + total * fit + 60.0, glint)
		var h := px * 0.9 * fit
		draw_colored_polygon(PackedVector2Array([Vector2(gx, y - h), Vector2(gx + 34, y - h), Vector2(gx + 4, y + 8), Vector2(gx - 30, y + 8)]), Color(1, 1, 1, 0.22 * a))
	var line := smoothstep(0.05, 0.3, time - _r.hit_at) if not _still else 1.0
	draw_rect(Rect2(size.x * 0.5 - total * fit * 0.5 * line, y + px * 0.16 * fit, total * fit * line, 5.0), Color(HOT, a))
