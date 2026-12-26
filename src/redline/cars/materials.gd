class_name RedlineMaterials
## The three materials of the REDLINE cars (docs/redline/CONTRACT.md, "Car model"): the paint (one per car),
## the glass and the parts (shared by every car). The parts material looks each vertex's kind up in LOOKS.

const PAINT := preload("res://src/redline/cars/paint.gdshader")
const GLASS := preload("res://src/redline/cars/glass.gdshader")
const PARTS := preload("res://src/redline/cars/parts.gdshader")
const RULES: RedlineVisualRules = preload("res://data/redline/car_visual.tres")
## Dark, saturated and light paints all need some metal; whites and yellows go milky with much of it.
const METAL_LIGHT := 0.10
const METAL_DARK := 0.35
const PIGMENT_LIGHT := 0.6  ## light paints would bleach in full sun
const PIGMENT_DARK := 1.0

## Kinds of part, in the order of their index in the vertex colours: the same list as in
## tools/blender/build.py, and parts.gdshader names three of them. Only ever add at the end.
const KINDS: Array[String] = ["trim", "grille", "interior", "plate", "carbon", "chrome", "paint2", "light_head",
	"light_drl", "light_tail", "tyre", "rim", "disc", "caliper", "glass_far"]
const HONEYCOMB := 1.0
const TWILL := 2.0
const DRILLED := 3.0
## kind: [colour, metal, roughness, specular, [pattern, cell (m), mean share of the colour, second colour]]
const LOOKS := {
	"trim": [Color(0.155, 0.155, 0.16), 0.0, 0.5, 0.3],
	"grille": [Color(0.16, 0.16, 0.165), 0.0, 0.5, 0.4, [HONEYCOMB, 0.024, 0.4, Color(0.015, 0.015, 0.015)]],
	"interior": [Color(0.27, 0.27, 0.285), 0.0, 0.8, 0.25],
	"plate": [Color(0.55, 0.55, 0.53), 0.0, 0.45, 0.4],
	"carbon": [Color(0.17, 0.17, 0.18), 0.0, 0.32, 0.5, [TWILL, 0.022, 0.4, Color(0.05, 0.05, 0.053)]],
	"chrome": [Color(0.75, 0.75, 0.77), 1.0, 0.14, 0.5],
	"paint2": [Color(0.05, 0.05, 0.055), 0.0, 0.2, 0.6],
	"light_head": [Color(0.85, 0.93, 1.0), 0.0, 0.2, 0.5],
	"light_drl": [Color(0.85, 0.94, 1.0), 0.0, 0.2, 0.5],
	"light_tail": [Color(0.45, 0.008, 0.01), 0.0, 0.2, 0.5],
	"tyre": [Color(0.215, 0.213, 0.21), 0.0, 0.9, 0.25],
	"rim": [Color.WHITE, 0.6, 0.32, 0.4],
	"disc": [Color(0.36, 0.36, 0.37), 0.7, 0.4, 0.4, [DRILLED, 0.017, 0.85, Color(0.05, 0.05, 0.05)]],
	"caliper": [Color.WHITE, 0.0, 0.3, 0.4],
	"glass_far": [Color(0.05, 0.06, 0.07), 0.0, 0.04, 0.7],  # LOD1 and 2 have no cabin to look into
}

static var mirrored: Dictionary = {}  ## what the cars mirror now (shader globals, project.godot)
static var _parts: ShaderMaterial
static var _glass: ShaderMaterial

## What stands beside and over the road of this world, for the cars to mirror (horizon.gdshaderinc);
## null: nothing, as in the showroom.
static func mirror_world(look: RedlineWorldLook) -> void:
	mirrored = {&"mirror_over": Vector4.ZERO, &"mirror_side": Vector4.ZERO, &"mirror_dark": Vector4.ZERO, &"road_dirt": Vector4.ZERO}
	if look != null:
		mirrored = {&"mirror_over": _tint(look.mirror_over, look.mirror_over_every), &"mirror_side": _tint(look.mirror_side, look.mirror_side_height),
			&"mirror_dark": _tint(look.mirror_dark, look.mirror_dark.a), &"road_dirt": _tint(look.road_dirt, look.road_dirt.a)}
	for k: StringName in mirrored:
		RenderingServer.global_shader_parameter_set(k, mirrored[k])

static func _tint(c: Color, w: float) -> Vector4:
	var l := c.srgb_to_linear()
	return Vector4(l.r, l.g, l.b, w)

static func paint(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.resource_name = "paint"
	m.shader = PAINT
	m.set_shader_parameter(&"wear_noise", SurfaceValues.NOISE)
	m.set_shader_parameter(&"paint_normal", load(CarPaint.COAT + "normal.png"))
	m.set_shader_parameter(&"paint_orm", load(CarPaint.COAT + "orm.png"))
	set_paint(m, color)
	return m

static func set_paint(m: ShaderMaterial, color: Color) -> void:
	m.set_shader_parameter(&"paint", color)
	m.set_shader_parameter(&"metal", metal_of(color))
	m.set_shader_parameter(&"pigment", lerpf(PIGMENT_DARK, PIGMENT_LIGHT, _lightness(color)))

## The livery of a look on a paint material, after set_paint: the finish scales the colour's own metal.
static func dress(m: ShaderMaterial, look: Dictionary, color: Color) -> void:
	var rules := RedlineLivery.RULES
	var s := RedlineLivery.clean(look)
	var f := rules.finishes.find(s["finish"])
	m.set_shader_parameter(&"livery", RedlineLivery.shader_index(s["livery"]))
	m.set_shader_parameter(&"livery_a", Color.html(s["second"]))
	m.set_shader_parameter(&"metal", clampf(metal_of(color) * rules.metal[f], 0.0, 1.0))
	m.set_shader_parameter(&"gloss_rough", rules.rough[f])
	m.set_shader_parameter(&"lacquer", rules.lacquer[f])
	m.set_shader_parameter(&"flake", rules.flake[f])
	m.set_shader_parameter(&"pearl", rules.pearl[f])
	m.set_shader_parameter(&"matte", rules.matte[f])

## The metal a glossy paint of this colour wants.
static func metal_of(color: Color) -> float:
	return lerpf(METAL_DARK, METAL_LIGHT, _lightness(color))

static func _lightness(color: Color) -> float:
	return clampf(color.get_luminance() * 1.4, 0.0, 1.0)

static func glass() -> ShaderMaterial:
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.resource_name = "glass"
		_glass.shader = GLASS
	return _glass

static func parts() -> ShaderMaterial:
	if _parts != null:
		return _parts
	_parts = ShaderMaterial.new()
	_parts.resource_name = "parts"
	_parts.shader = PARTS
	_parts.set_shader_parameter(&"tread_normal", load(CarMaterials.TEX + "tread_normal.png"))
	_parts.set_shader_parameter(&"tread_orm", load(CarMaterials.TEX + "tread_orm.png"))
	var color := PackedColorArray()
	var dark := PackedColorArray()
	var glow := PackedVector3Array()
	var surface: Array[Vector4] = []
	var pattern: Array[Vector4] = []
	for kind in KINDS:
		var l: Array = LOOKS[kind]
		color.append(l[0])
		surface.append(Vector4(l[1], l[2], l[3], 0.0))
		var p: Array = l[4] if l.size() > 4 else [0.0, 1.0, 1.0, Color.BLACK]
		pattern.append(Vector4(p[0], p[1], p[2], 0.0))
		dark.append(p[3])
		glow.append(glow_of(kind))
	_parts.set_shader_parameter(&"look_color", color)
	_parts.set_shader_parameter(&"look_dark", dark)
	_parts.set_shader_parameter(&"look_glow", glow)
	_parts.set_shader_parameter(&"look_surface", _packed(surface))
	_parts.set_shader_parameter(&"look_pattern", _packed(pattern))
	_parts.set_shader_parameter(&"brake_glow", _light(RULES.brake_color, RULES.brake_energy))
	return _parts

static func _packed(v: Array[Vector4]) -> PackedVector4Array:
	return PackedVector4Array(v)

static func glow_of(kind: String) -> Vector3:
	match kind:
		"light_head":
			return _light(RULES.head_color, RULES.head_energy)
		"light_drl":
			return _light(RULES.head_color, RULES.drl_energy)
		"light_tail":
			return _light(RULES.tail_color, RULES.tail_energy)
	return Vector3.ZERO

static func _light(c: Color, energy: float) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b) * energy

## The kinds of part a "parts" surface holds (from its vertex colours).
static func kinds_in(mesh: Mesh, surface: int) -> Array[String]:
	var out: Array[String] = []
	var seen := {}
	for c: Color in mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]:
		seen[c.g8] = true
	for k: int in seen:
		out.append(KINDS[k] if k < KINDS.size() else "?")
	return out
