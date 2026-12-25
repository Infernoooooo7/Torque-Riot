class_name EdgeFlash
extends RefCounted
## The short flash along a car's edges as it boosts or raises its shield (EdgeLight), on the car's own paint.

var left: float = 0.0  ## 1 as it starts, 0 when it is over
var _color := Vector3.ZERO

func start(color: Color) -> void:
	var p := GraphicsSettings.current
	if p != null and not p.edge_light:
		return
	var c := color.srgb_to_linear()
	_color = Vector3(c.r, c.g, c.b) * EdgeLight.values().flash
	left = 1.0

func step(delta: float, paint: ShaderMaterial) -> void:
	if left <= 0.0 or paint == null:
		return
	left = maxf(0.0, left - delta / EdgeLight.values().flash_time)
	paint.set_shader_parameter(&"flash", _color * left * left)
