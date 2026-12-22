class_name RedlineSky
extends RefCounted
## Sky material of a REDLINE world: a panorama turned so its sun is where the sun light is, or the
## night city sky (theme.sky_mode "redline_night").

static func material(theme: MapTheme) -> Material:
	if theme.sky_mode == "hdri":
		var m := ShaderMaterial.new()
		m.shader = load("res://src/shaders/redline/sky_panorama.gdshader")
		m.set_shader_parameter("pano", load(theme.hdri))
		m.set_shader_parameter("energy", theme.sky_energy)
		m.set_shader_parameter("turn", theme.get("sky_turn"))
		m.set_shader_parameter("haze", theme.fog_color)
		var look := theme as RedlineWorldLook
		if look != null:
			m.set_shader_parameter("tint", look.sky_tint)
			m.set_shader_parameter("bloom", look.sun_bloom)
			m.set_shader_parameter("haze_amount", look.haze)
		return m
	var n := ShaderMaterial.new()
	n.shader = load("res://src/shaders/redline/sky_%s.gdshader" % theme.sky_mode)
	n.set_shader_parameter("noise_tex", RedlineWorld.noise_texture())
	return n
