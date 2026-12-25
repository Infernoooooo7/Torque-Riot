class_name EdgeLight
extends Resource
## Rim light (graphics brief, effect 8): what the sky lays along a car where it turns away from the eye, a brighter one
## in their own colour on pickups, and a flash over a car that boosts or raises its shield. Values in
## data/edge_light.tres, sent to every shader at once (edge.gdshaderinc). A "rim" is part of a wheel in this code.

@export_group("Cars, from the sky")
@export_range(1.0, 8.0, 0.1) var power: float = 4.0  ## higher: a thinner edge
@export_range(0.0, 1.0, 0.01) var by_day: float = 0.3
@export_range(0.0, 1.0, 0.01) var by_night: float = 0.2
@export_range(0.0, 1.0, 0.05) var tint: float = 0.7  ## how much of it is the sky's own colour, the rest is white
@export_group("Pickups, in their own colour")
@export_range(1.0, 8.0, 0.1) var pickup_power: float = 2.0
@export_range(0.0, 3.0, 0.05) var pickup: float = 1.0
@export_group("Flash on boost and shield")
@export_range(1.0, 8.0, 0.1) var flash_power: float = 2.0
@export_range(0.0, 3.0, 0.05) var flash: float = 1.0
@export_range(0.1, 1.0, 0.05) var flash_time: float = 0.45  ## s

static var sent_sky := Vector4.ZERO  ## edge_sky as last sent
static var sent_lamp := Vector4.ZERO  ## edge_lamp as last sent
static var _sky := Vector3.ZERO  ## of the world on the screen
static var _values: EdgeLight

static func values() -> EdgeLight:
	if _values == null:
		_values = load("res://data/edge_light.tres")
	return _values

## The light along an edge under this sky: the colour of its haze, as strong as the hour allows (told by Bloom.dress).
static func of_sky(env: Environment) -> Vector3:
	var v := values()
	var b := Bloom.values()
	var c := env.fog_light_color.srgb_to_linear()
	var most := maxf(c.r, maxf(c.g, maxf(c.b, 0.001)))
	var day := clampf(inverse_lerp(b.night_to, b.day_from, float(env.get_meta(&"bloom", 0.0))), 0.0, 1.0)
	return Vector3.ONE.lerp(Vector3(c.r, c.g, c.b) / most, v.tint) * lerpf(v.by_night, v.by_day, day)

## The world on the screen decides (another may be built while this one is driven).
static func live(env: Environment) -> void:
	_sky = of_sky(env)
	apply(GraphicsSettings.current)

static func apply(p: GraphicsPreset) -> void:
	var v := values()
	var on := 1.0 if p == null or p.edge_light else 0.0
	sent_sky = Vector4(_sky.x * on, _sky.y * on, _sky.z * on, v.power)
	sent_lamp = Vector4(v.pickup * on, v.pickup_power, v.flash_power, 0.0)
	RenderingServer.global_shader_parameter_set(&"edge_sky", sent_sky)
	RenderingServer.global_shader_parameter_set(&"edge_lamp", sent_lamp)
