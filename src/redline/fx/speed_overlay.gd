class_name RedlineSpeedOverlay
extends CanvasLayer
## The screen's edges at speed: streaks (and on HIGH a radial blur) drawn on a ring, so the middle of the
## screen is never touched, under the HUD. Hidden (no draw at all) below the speed where it starts.

const RING := 40  ## segments
const HOLE := 0.27  ## the untouched middle, share of the screen's half size
const CENTER := Vector2(0.5, 0.42)
const STREAKS := preload("res://src/redline/fx/shaders/streaks.gdshader")
const BLUR := preload("res://src/redline/fx/shaders/radial_blur.gdshader")
const VISIBLE_FROM := 0.02

var streaks: MeshInstance2D
var blur: MeshInstance2D
var _phase: float = 0.0
var _size := Vector2.ZERO

func _ready() -> void:
	name = "SpeedOverlay"
	layer = 4
	blur = _part("Blur", BLUR)
	streaks = _part("Streaks", STREAKS)

func _part(n: String, shader: Shader) -> MeshInstance2D:
	var m := MeshInstance2D.new()
	m.name = n
	var mat := ShaderMaterial.new()
	mat.shader = shader
	m.material = mat
	m.visible = false
	add_child(m)
	return m

func _resize(vp: Vector2) -> void:
	_size = vp
	var mesh := _ring(vp)
	streaks.mesh = mesh
	blur.mesh = mesh
	(streaks.material as ShaderMaterial).set_shader_parameter(&"aspect", Vector2(vp.x / maxf(vp.y, 1.0), 1.0))

## The screen with an oval hole in it, UV = screen position.
static func _ring(vp: Vector2) -> ArrayMesh:
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var angles: Array[float] = []
	for i in RING:
		angles.append(TAU * i / RING)
	for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:  # the corners exactly
		angles.append(fposmod((c - CENTER).angle(), TAU))
	angles.sort()
	for a in angles:
		var d := Vector2.from_angle(a)
		var t := INF  # out to the edge of the screen
		if absf(d.x) > 0.0001:
			t = minf(t, ((1.0 if d.x > 0.0 else 0.0) - CENTER.x) / d.x)
		if absf(d.y) > 0.0001:
			t = minf(t, ((1.0 if d.y > 0.0 else 0.0) - CENTER.y) / d.y)
		for p: Vector2 in [CENTER + d * HOLE, CENTER + d * t]:
			uvs.append(p)
			verts.append(p * vp)
	var n := angles.size()
	for i in n:
		var a := i * 2
		var b := ((i + 1) % n) * 2
		idx.append_array(PackedInt32Array([a, a + 1, b, b, a + 1, b + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## `feel` 0..1+, `nitro` 0..1, `speed` m/s.
func show_speed(feel: float, nitro: float, speed: float, b: RedlineFxBudget, t: RedlineShowTuning, delta: float) -> void:
	var strength := feel * t.streak_max * b.streaks
	streaks.visible = strength > VISIBLE_FROM
	blur.visible = b.blur and feel * t.blur_max > 0.004
	if not streaks.visible and not blur.visible:
		return
	var vp := get_viewport().get_visible_rect().size
	if vp != _size:
		_resize(vp)
	_phase = fposmod(_phase + speed * 0.03 * delta, 1000.0)
	if streaks.visible:
		var m := streaks.material as ShaderMaterial
		m.set_shader_parameter(&"strength", strength)
		m.set_shader_parameter(&"phase", _phase)
		m.set_shader_parameter(&"nitro", nitro)
	if blur.visible:
		(blur.material as ShaderMaterial).set_shader_parameter(&"reach", t.blur_max * feel * 1.25)
