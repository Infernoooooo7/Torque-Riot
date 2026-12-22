class_name RedlineMaterials
## The materials of the REDLINE cars, by surface name (docs/redline/CONTRACT.md, "Car model"). One shared
## instance each, except the paint (per car) and the rims and calipers (per colour).

const PAINT := preload("res://src/redline/cars/paint.gdshader")
const GLASS := preload("res://src/redline/cars/glass.gdshader")
const PATTERN := preload("res://src/redline/cars/mesh_pattern.gdshader")
const RULES: RedlineVisualRules = preload("res://data/redline/car_visual.tres")
## Dark, saturated and light paints all need some metal; whites and yellows go milky with much of it.
const METAL_LIGHT := 0.18
const METAL_DARK := 0.55

static var _shared: Dictionary = {}

static func paint(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.resource_name = "paint"
	m.shader = PAINT
	set_paint(m, color)
	return m

static func set_paint(m: ShaderMaterial, color: Color) -> void:
	m.set_shader_parameter(&"paint", color)
	m.set_shader_parameter(&"metal", lerpf(METAL_DARK, METAL_LIGHT, clampf(color.get_luminance() * 1.4, 0.0, 1.0)))

## The shared material of surface `kind`; null for paint and unknown names.
static func shared(kind: String) -> Material:
	if _shared.has(kind):
		return _shared[kind]
	var m: Material = null
	match kind:
		"glass":
			var g := ShaderMaterial.new()
			g.shader = GLASS
			m = g
		"paint2":
			m = _flat(Color(0.012, 0.012, 0.014), 0.0, 0.22)
		"carbon":
			m = _pattern(1, Color(0.075, 0.075, 0.08), Color(0.008, 0.008, 0.009), 0.022, 0.0, 0.42, 1.0)
		"grille":
			m = _pattern(0, Color(0.05, 0.05, 0.053), Color(0.002, 0.002, 0.002), 0.024, 0.0, 0.5, 0.0)
		"disc":
			m = _pattern(2, Color(0.42, 0.42, 0.43), Color(0.02, 0.02, 0.02), 0.0, 0.8, 0.34, 0.0)
		"trim":
			m = _flat(Color(0.02, 0.02, 0.021), 0.0, 0.5)
		"interior":
			m = _flat(Color(0.045, 0.045, 0.05), 0.0, 0.8)
		"tyre":
			m = _flat(Color(0.022, 0.022, 0.023), 0.0, 0.82)
		"chrome":
			m = _flat(Color(0.75, 0.75, 0.77), 1.0, 0.14)
		"plate":
			m = _flat(Color(0.55, 0.55, 0.53), 0.0, 0.45)
		"light_head":
			m = _lamp(Color(0.85, 0.93, 1.0), RULES.head_energy)
		"light_drl":
			m = _lamp(Color(0.85, 0.94, 1.0), RULES.drl_energy)
		"far":  # LOD2's trim surface: the vertices carry the colours
			m = _flat(Color.WHITE, 0.0, 0.45)
	if m != null:
		m.resource_name = kind
	_shared[kind] = m
	return m

## Rims and calipers, one per colour.
static func rim(c: Color) -> StandardMaterial3D:
	return _cached("rim" + c.to_html(false), c, 0.9, 0.3)

static func caliper(c: Color) -> StandardMaterial3D:
	return _cached("caliper" + c.to_html(false), c, 0.0, 0.3)

static func _cached(key: String, c: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	if not _shared.has(key):
		_shared[key] = _flat(c, metallic, roughness)
	return _shared[key]

static func _flat(c: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metallic
	m.roughness = roughness
	m.vertex_color_use_as_albedo = true  # baked occlusion
	return m

static func _lamp(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.2
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m

static func _pattern(kind: int, bright: Color, dark: Color, cell: float, metal: float, rough: float, coat: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PATTERN
	m.set_shader_parameter(&"kind", kind)
	m.set_shader_parameter(&"bright", bright)
	m.set_shader_parameter(&"dark", dark)
	if cell > 0.0:
		m.set_shader_parameter(&"cell", cell)
	m.set_shader_parameter(&"metal", metal)
	m.set_shader_parameter(&"rough", rough)
	m.set_shader_parameter(&"coat", coat)
	return m
