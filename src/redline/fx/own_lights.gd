class_name RedlineOwnLights
extends Node3D
## Your own car at night: its headlights as a cheap pool on the road ahead, and the circuit's baked light
## (RedlineTrack.light_at) washed over its body. Two materials, no real lights; off in daylight.

const BEAM := preload("res://src/redline/fx/shaders/beam.gdshader")
const FILL := preload("res://src/redline/fx/shaders/fill.gdshader")
const NIGHT_BASE := Color(0.3, 0.36, 0.5)  ## the sky's own glow, where no lamp reaches
const LIGHT_MAX := 1.6
const FOLLOW := 7.0  ## /s
const LOOK := 34.0  ## m ahead where the road's height is read
const RISE_MAX := 0.012
const BRIGHT_SHARE := 0.45  ## less headlight where the street is bright already

var car_fx: RedlineCarFx
var beam: MeshInstance3D
var lit: float = 0.0  ## 0 day .. 1 night
var light := Color(0, 0, 0)
var _beam_mat := ShaderMaterial.new()
var _fill_mat := ShaderMaterial.new()
var _washed: bool = false

func setup(c: RedlineCarFx, nose_z: float) -> void:
	name = "OwnLights"
	car_fx = c
	_beam_mat.shader = BEAM
	_fill_mat.shader = FILL
	beam = MeshInstance3D.new()
	beam.name = "Beam"
	beam.mesh = RedlineFxArt.strip(10, 18)
	beam.material_override = _beam_mat
	beam.custom_aabb = AABB(Vector3(-10, -30, -60), Vector3(20, 60, 60))
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position.z = nose_z
	beam.visible = false
	add_child(beam)

func update(track: RaceTrack, wash: bool, t: RedlineShowTuning, delta: float) -> void:
	var rt := track as RedlineTrack
	var i := car_fx.hint
	var dark := track != null and track.theme != null and track.theme.night or (rt != null and i >= 0 and rt.covered_at(i))
	lit = move_toward(lit, 1.0 if dark and not car_fx.car.disabled else 0.0, FOLLOW * 0.5 * delta)
	beam.visible = lit > 0.01
	if beam.visible:
		var here := rt.light_at(car_fx.last_xform.origin, i) if rt != null and i >= 0 else Color(0, 0, 0)
		var k := 1.0 - exp(-FOLLOW * delta)
		light = light.lerp(Color(minf(here.r, LIGHT_MAX), minf(here.g, LIGHT_MAX), minf(here.b, LIGHT_MAX)), k)
		var bright := clampf(light.get_luminance(), 0.0, 1.0)
		_beam_mat.set_shader_parameter(&"power", t.headlight_pool * lit * lerpf(1.0, BRIGHT_SHARE, bright))
		if track.path != null and i >= 0:
			_beam_mat.set_shader_parameter(&"rise", _rise(track.path, i))
	_wash(wash and lit > 0.01)
	if _washed:
		var c := (light + NIGHT_BASE) * lit * t.car_wash
		_fill_mat.set_shader_parameter(&"light", Vector3(c.r, c.g, c.b))

## The colour the lamps bring out on the body.
func wash_tint() -> Color:
	var c: Variant = _fill_mat.get_shader_parameter(&"body")
	return c if c is Color else Color.WHITE

## The road ahead against the car's own plane: + = it climbs.
func _rise(path: TrackPath, i: int) -> float:
	var x := car_fx.last_xform
	var p := path.pos_at(path.dist_of(i) + LOOK)
	var base := path.positions[posmod(i, path.count())]
	return clampf((p - base).dot(x.basis.y) / (LOOK * LOOK), -RISE_MAX, RISE_MAX)

func _wash(on: bool) -> void:
	if on == _washed:
		return
	_washed = on
	# The body only: over the contact shadow it would glow, and wheels sit in the dark anyway.
	var v := car_fx.car.visual as RedlineCarVisual
	var body: MeshInstance3D = v.lod_body(0) if v != null else null
	if v != null and on:
		_fill_mat.set_shader_parameter(&"body", v.body_color())
	if body != null:
		body.material_overlay = _fill_mat if on else null
