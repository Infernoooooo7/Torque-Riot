class_name Mist
extends Resource
## The look of fog without volumes (graphics brief, effect 9; the Mobile renderer has none): distance takes the sky's
## colour, soft cards of mist stand at the foot of the hills and in tunnels, a sheet of it lies in the valleys.
## Values in data/mist.tres. How thick the plain haze is stays with each map (fog_density) and the weather.

@export_group("Haze in the distance")
@export_range(0.0, 1.0, 0.05) var sky_by_day: float = 0.45  ## share of its colour read from the sky behind
@export_range(0.0, 1.0, 0.05) var sky_by_night: float = 0.0
@export_range(0.0, 0.5, 0.01) var sun_glow: float = 0.12  ## how much haze lights up towards the sun
@export_group("Banks")
@export_range(0.0, 1.0, 0.05) var thick: float = 0.55
@export var size_from: Vector2 = Vector2(80, 12)  ## m, REDLINE's
@export var size_to: Vector2 = Vector2(150, 24)
@export var yard_from: Vector2 = Vector2(34, 6)  ## m, round RIOT's arenas
@export var yard_to: Vector2 = Vector2(66, 12)
@export var near_clear: Vector2 = Vector2(16, 46)  ## m from the eye: none .. all of it
@export_range(0.0, 5.0, 0.1) var drift: float = 1.3  ## m/s
@export_range(0.0, 0.3, 0.01) var lamp_light: float = 0.07  ## what lamps give it at night
@export_group("Valleys")
@export_range(0.0, 1.0, 0.05) var low: float = 0.5
@export_range(2.0, 60.0, 1.0) var low_deep: float = 16.0  ## m under the land around, where it is at its thickest
@export_group("Tunnels")
@export_range(0.0, 0.3, 0.01) var tunnel: float = 0.08
@export_range(10.0, 60.0, 1.0) var tunnel_every: float = 26.0  ## m
@export var tunnel_clear: Vector2 = Vector2(16, 60)  ## m
@export_group("Sunbeams")
@export_range(0.0, 0.5, 0.01) var beam: float = 0.17
@export_range(4.0, 40.0, 1.0) var beam_top: float = 17.0  ## m over the road
@export_range(4.0, 20.0, 0.5) var beam_wide: float = 11.0  ## m

static var sent := Vector4.ZERO  ## the global mist_air as last sent
static var _values: Mist

static func values() -> Mist:
	if _values == null:
		_values = load("res://data/mist.tres")
	return _values

## Haze of a map: which part of the sky's colour it takes, on these graphics. `clear`: 1 in the map's own haze,
## towards 0 the thicker the weather makes it: behind fog there is no sky to take a colour from. Never quite 0,
## that would be another pipeline in the middle of a race.
static func apply(env: Environment, theme: MapTheme, p: GraphicsPreset, clear: float) -> void:
	var v := values()
	clear = maxf(clear * clear, 0.001)
	var on := p == null or p.sky_haze
	env.fog_aerial_perspective = (v.sky_by_night if theme.night else v.sky_by_day) * clear if on else 0.0
	# where fog tints the sky too, the glow would wash the painted sky out
	env.fog_sun_scatter = v.sun_glow * clear if on and not theme.night and theme.fog_sky_affect <= 0.0 else 0.0

## The world on the screen gives all mist its colour (another may be built while this one is driven).
static func live(env: Environment) -> void:
	var c := env.fog_light_color.srgb_to_linear() * env.fog_light_energy
	sent = Vector4(c.r, c.g, c.b, 1.0)
	RenderingServer.global_shader_parameter_set(&"mist_air", sent)

static func _material(shader: Shader, theme: MapTheme) -> ShaderMaterial:
	var v := values()
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("noise_tex", SurfaceValues.NOISE)
	m.set_shader_parameter("near_clear", v.near_clear)
	m.set_shader_parameter("drift", v.drift)
	m.set_shader_parameter("to_sun", Basis.from_euler(theme.sun_rotation_deg * (PI / 180.0)).z)
	m.set_shader_parameter("lamp_light", theme.lamp_color * v.lamp_light if theme.night else Color.BLACK)
	m.set_shader_parameter("sun_tint", Color.BLACK if theme.night else theme.sun_color * theme.sun_energy * v.sun_glow)
	return m

static func bank_material(theme: MapTheme, share: float = 1.0) -> ShaderMaterial:
	var m := _material(load("res://src/shaders/mist.gdshader"), theme)
	m.set_shader_parameter("thick", values().thick * share)
	return m

static func tunnel_material(theme: MapTheme, lamps: Color) -> ShaderMaterial:
	var m := _material(load("res://src/shaders/mist.gdshader"), theme)
	m.set_shader_parameter("thick", values().tunnel)
	m.set_shader_parameter("near_clear", values().tunnel_clear)
	m.set_shader_parameter("across", 1.0)
	m.set_shader_parameter("lamps", lamps)
	m.set_shader_parameter("grain", 22.0)
	return m

static func low_material(theme: MapTheme) -> ShaderMaterial:
	var m := _material(load("res://src/shaders/mist_low.gdshader"), theme)
	m.set_shader_parameter("thick", values().low)
	return m

## One metre square, standing on its foot; `m` is worn by the whole set.
static func card(m: Material) -> QuadMesh:
	var q := QuadMesh.new()
	q.center_offset = Vector3(0, 0.5, 0)
	q.material = m
	q.custom_aabb = AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE)  # it turns to the eye
	return q

## Where a bank stands: `size` in metres, its foot at `at`.
static func place(at: Vector3, size: Vector2) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(size.x, size.y, size.x)), at)

## Mist round a RIOT arena, between the yard and what stands behind it. `inside`: a few thin wisps on the floor.
static func ring(arena: GreyboxArena, half: float, inside: int = 0) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var v := values()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var xf: Array = []
	var n := clampi(int(half * 0.28), 10, 30)
	for k in n:
		var a := (k + rng.randf_range(-0.3, 0.3)) * TAU / n
		var way := Vector3(cos(a), 0, sin(a))
		var to_edge := half / maxf(absf(way.x), absf(way.z))  # the yard is square
		xf.append(place(way * (to_edge + rng.randf_range(12.0, 58.0)), v.yard_from.lerp(v.yard_to, rng.randf())))
	out.append(ThemeKit.scatter(arena, "MistBank", card(bank_material(arena.theme, arena.theme.mist)), xf))
	if inside > 0:
		var wisps: Array = []
		for k in inside:
			wisps.append(place(Vector3(rng.randf_range(-half, half), 0, rng.randf_range(-half, half)) * 0.85, Vector2(rng.randf_range(16, 26), rng.randf_range(2.5, 4.5))))
		out.append(ThemeKit.scatter(arena, "MistWisps", card(bank_material(arena.theme, arena.theme.mist * 0.45)), wisps))
	for m in out:
		(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out
