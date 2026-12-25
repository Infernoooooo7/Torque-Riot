class_name ShadeValues
extends Resource
## Ambient occlusion in both games (graphics brief, effect 5), tuned in data/shade.tres. The Mobile renderer has no
## screen-space occlusion, so all of it is baked or a soft patch: where things touch the ground (BakedAO, the
## shadow under each car), how much sky a spot of ground sees (light_tex in RIOT's yards, the second channel of
## REDLINE's baked sun), and occlusion worked into the models.

@export_group("Where things touch the ground")
@export_range(0.0, 1.0, 0.05) var foot_dark: float = 0.5  ## light the ground loses right at a wall
@export_range(0.3, 3.0, 0.1) var foot_width: float = 1.4  ## m until none is lost
@export_group("Under RIOT's cars")
@export_range(0.0, 1.0, 0.01) var car_grow: float = 0.17  ## m the shadow reaches past the body
@export_range(0.1, 2.0, 0.05) var car_fade: float = 0.5  ## s in the air until it is gone
@export_group("Open sky")
@export_range(0.0, 1.0, 0.05) var sky: float = 0.75  ## how much of it counts
@export_range(0.0, 1.0, 0.05) var in_sun: float = 0.3  ## share that sunlight and lamps lose too

static var sent := Vector4.ZERO  ## the global shade_open as last sent
static var _values: ShadeValues

static func values() -> ShadeValues:
	if _values == null:
		_values = load("res://data/shade.tres")
	return _values

static func apply(p: GraphicsPreset) -> void:
	var v := values()
	sent = Vector4(v.sky if p.occlusion else 0.0, v.in_sun, 0.0, 0.0)
	RenderingServer.global_shader_parameter_set(&"shade_open", sent)
