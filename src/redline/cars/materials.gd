class_name RedlineMaterials
## The materials of the REDLINE cars, by surface name (docs/redline/CONTRACT.md, "Car model"). One shared
## instance each, except the paint (per car) and the rims and calipers (per colour).

const PAINT := preload("res://src/redline/cars/paint.gdshader")
const GLASS := preload("res://src/redline/cars/glass.gdshader")
const SOLID := preload("res://src/redline/cars/solid.gdshader")
const PATTERN := preload("res://src/redline/cars/mesh_pattern.gdshader")
const RULES: RedlineVisualRules = preload("res://data/redline/car_visual.tres")
## Dark, saturated and light paints all need some metal; whites and yellows go milky with much of it.
const METAL_LIGHT := 0.10
const METAL_DARK := 0.35
const PIGMENT_LIGHT := 0.6  ## light paints would bleach in full sun
const PIGMENT_DARK := 1.0

static var _shared: Dictionary = {}

static func paint(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.resource_name = "paint"
	m.shader = PAINT
	set_paint(m, color)
	return m

static func set_paint(m: ShaderMaterial, color: Color) -> void:
	m.set_shader_parameter(&"paint", color)
	var light := clampf(color.get_luminance() * 1.4, 0.0, 1.0)
	m.set_shader_parameter(&"metal", lerpf(METAL_DARK, METAL_LIGHT, light))
	m.set_shader_parameter(&"pigment", lerpf(PIGMENT_DARK, PIGMENT_LIGHT, light))

## The contract's name of a surface. The importer numbers repeated names ("rim2"), but "paint2" is a name of
## its own: the model's material says which it is.
static func kind_of(mesh: Mesh, surface: int) -> String:
	var own := mesh.surface_get_material(surface)
	if own != null and own.resource_name.begins_with("paint2"):
		return "paint2"
	return mesh.surface_get_name(surface).rstrip("0123456789")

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
		"glass_far":  # LOD1 has no cabin to look into
			m = _flat(Color(0.05, 0.06, 0.07), 0.0, 0.04, 0.7)
		"paint2":
			m = _flat(Color(0.05, 0.05, 0.055), 0.0, 0.2, 0.6)
		"carbon":
			m = _pattern(1, Color(0.17, 0.17, 0.18), Color(0.05, 0.05, 0.053), 0.022, 0.0, 0.42, 0.2)
		"grille":
			m = _pattern(0, Color(0.16, 0.16, 0.165), Color(0.015, 0.015, 0.015), 0.024, 0.0, 0.5, 0.0)
		"disc":
			m = _pattern(2, Color(0.36, 0.36, 0.37), Color(0.05, 0.05, 0.05), 0.0, 0.7, 0.4, 0.0)
		"trim":
			m = _flat(Color(0.07, 0.07, 0.073), 0.0, 0.5, 0.3)
		"interior":
			m = _flat(Color(0.27, 0.27, 0.285), 0.0, 0.8, 0.25)
		"tyre":
			m = _flat(Color(0.10, 0.10, 0.102), 0.0, 0.85, 0.25)
		"chrome":
			m = _flat(Color(0.75, 0.75, 0.77), 1.0, 0.14)
		"plate":
			m = _flat(Color(0.55, 0.55, 0.53), 0.0, 0.45)
		"light_head":
			m = _lamp(Color(0.85, 0.93, 1.0), RULES.head_energy)
		"light_tail":
			m = _lamp(Color(0.35, 0.004, 0.006), RULES.tail_energy, Color(1.0, 0.0, 0.012))
		"light_brake":
			m = _lamp(Color(0.9, 0.02, 0.02), RULES.brake_energy, Color(1.0, 0.01, 0.015))
		"light_drl":
			m = _lamp(Color(0.85, 0.94, 1.0), RULES.drl_energy)
		"far":  # LOD2's trim surface: the vertices carry the colours
			m = _flat(Color.WHITE, 0.0, 0.45, 0.15)
			(m as ShaderMaterial).set_shader_parameter(&"vertex_color", true)
	if m != null:
		m.resource_name = kind
	_shared[kind] = m
	return m

## Rims and calipers, one per colour.
static func rim(c: Color) -> ShaderMaterial:
	return _cached("rim" + c.to_html(false), c, 0.6, 0.32)

static func caliper(c: Color) -> ShaderMaterial:
	return _cached("caliper" + c.to_html(false), c, 0.0, 0.3)

static func _cached(key: String, c: Color, metallic: float, roughness: float) -> ShaderMaterial:
	if not _shared.has(key):
		_shared[key] = _flat(c, metallic, roughness)
	return _shared[key]

static func _flat(c: Color, metallic: float, roughness: float, spec: float = 0.4) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SOLID
	m.set_shader_parameter(&"albedo", c)
	m.set_shader_parameter(&"metal", metallic)
	m.set_shader_parameter(&"rough", roughness)
	m.set_shader_parameter(&"spec", spec)
	return m

static func _lamp(c: Color, energy: float, glow: Color = Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.2
	m.emission_enabled = true
	m.emission = glow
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
