class_name SoftLight
extends Resource
## Light that enters a thing and leaves it elsewhere (graphics brief, effect 10), without a screen-space pass: leaves
## glow with the sun behind them (leaf.gdshaderinc), skin has a warm edge to its shade (crowd.gdshader). Values in
## data/soft_light.tres.

@export_range(0.0, 3.0, 0.05) var through: float = 1.2  ## sun that comes through the thin parts of a leaf, 1: as much as lights its other side
@export var skin: Color = Color(0.34, 0.1, 0.05)  ## what the shaded side of skin gets of the sun

static var sent := Vector4(0, 1, 0, 0)  ## the global leaf_sun as last sent
static var _values: SoftLight

static func values() -> SoftLight:
	if _values == null:
		_values = load("res://data/soft_light.tres")
	return _values

## The world on the screen says where its sun is (another may be built while this one is driven).
static func live(sun: Node3D) -> void:
	var z := sun.global_basis.z.normalized()
	sent = Vector4(z.x, z.y, z.z, sent.w)
	apply(GraphicsSettings.current)

static func apply(p: GraphicsPreset) -> void:
	sent.w = values().through if p == null or p.leaf_glow else 0.0
	RenderingServer.global_shader_parameter_set(&"leaf_sun", sent)

## People: spectators bob, walkers don't.
static func people(params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/shaders/redline/crowd.gdshader")
	m.set_shader_parameter("warm", values().skin)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m
