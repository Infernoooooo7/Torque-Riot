class_name RedlineSky
extends RefCounted
## Sky material of a REDLINE world: a panorama turned so its sun is where the sun light is, or the
## night city sky (theme.sky_mode "redline_night").

const SMALL := "_2k."
const FINE := "_8k."  ## fetched by scripts/init.sh, not in git

static func material(theme: MapTheme) -> Material:
	if theme.sky_mode == "hdri":
		var m := ShaderMaterial.new()
		m.shader = load("res://src/shaders/redline/sky_panorama.gdshader")
		m.set_shader_parameter("pano", load(theme.hdri))
		var big := theme.hdri.replace(SMALL, FINE)
		var gpu := RenderingServer.has_os_feature("astc_hdr") or RenderingServer.has_os_feature("bptc")
		m.set_shader_parameter("pano_fine", load(pick(theme.hdri, GraphicsSettings.current.fine_sky, gpu, ResourceLoader.exists(big))))
		m.set_shader_parameter("energy", theme.sky_energy)
		m.set_shader_parameter("turn", theme.get("sky_turn"))
		m.set_shader_parameter("haze", theme.fog_color)
		var look := theme as RedlineWorldLook
		if look != null:
			m.set_shader_parameter("tint", look.sky_tint)
			m.set_shader_parameter("bloom", look.sun_bloom)
			m.set_shader_parameter("haze_amount", look.haze)
		return m
	if theme.sky_mode != "night":  # RIOT's own skies: space, deep sea, volcano
		return ThemeKit.procedural_sky(theme)
	var n := ShaderMaterial.new()
	n.shader = load("res://src/shaders/redline/sky_%s.gdshader" % theme.sky_mode)
	n.set_shader_parameter("noise_tex", SurfaceValues.NOISE)
	var night := theme as RedlineWorldLook
	if night != null and night.sky_colors.size() == 4:
		for k in 4:
			n.set_shader_parameter(["zenith", "mid", "horizon", "amber"][k], night.sky_colors[k])
	return n

## The picture of the sky the eye gets: the 8K one where the graphics level wants it, the GPU reads it packed and it is there.
static func pick(path: String, wanted: bool, gpu: bool, there: bool) -> String:
	return path.replace(SMALL, FINE) if wanted and gpu and there else path
