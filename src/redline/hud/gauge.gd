class_name RedlineGauge
## Builds REDLINE's shader-drawn arc gauges. Values are uniforms: nothing is redrawn per frame.

const SHADER := preload("res://src/redline/hud/gauge.gdshader")
const REV := {"start_angle": 2.62, "sweep": 3.1, "radius": 0.44, "width": 0.05, "segments": 32.0, "mark": 0.88,
	"low_color": Color(0.95, 0.96, 0.98), "high_color": Color(1.0, 0.7, 0.3), "warn_color": Color(1.0, 0.2, 0.12)}
const NITRO_RING := {"start_angle": -PI * 0.5, "sweep": TAU, "radius": 0.455, "width": 0.075, "segments": 0.0, "mark": 1.0,
	"low_color": Color(0.1, 0.6, 1.0), "high_color": Color(0.3, 1.0, 1.0), "warn_color": Color(0.7, 1.0, 1.0)}

static func make(params: Dictionary) -> ColorRect:
	var c := ColorRect.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = SHADER
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	c.material = m
	return c

const BURN_COLORS: Array[Color] = [Color(0.3, 1.0, 1.0), Color(0.3, 1.0, 1.0), Color(1.0, 0.62, 0.15), Color(0.3, 1.0, 0.5), Color(1.0, 0.2, 0.25)]

## The nitro ring while it burns: coloured by strength, with the mark for the second tap.
static func show_burn(c: ColorRect, level: int, mark: Vector2) -> void:
	var m := c.material as ShaderMaterial
	m.set_shader_parameter(&"high_color", BURN_COLORS[level])
	m.set_shader_parameter(&"zone", mark)

static func show_value(c: ColorRect, fill: float, hot: float) -> void:
	var m := c.material as ShaderMaterial
	m.set_shader_parameter(&"fill", fill)
	m.set_shader_parameter(&"hot", hot)
