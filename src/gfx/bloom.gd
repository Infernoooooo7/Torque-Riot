class_name Bloom
extends Resource
## What glows in both games (graphics brief, effect 7). Values in data/bloom.tres; lamps and pickups: Halo.
## The Mobile renderer cuts all light off at FilmTone.RANGE, and white paint, snow and the sky reach that by day:
## no threshold tells them from a lamp. So the glow runs where a map is dark enough to leave room between the
## whitest thing in its light and that limit, and is off elsewhere, which saves its passes.

const LEVELS := 7  ## the engine's blur levels, each half as fine as the one before

@export_group("What glows")
@export_range(0.9, 1.2, 0.01) var threshold: float = 1.0  ## of the light after exposure
@export_range(1.0, 1.3, 0.01) var over_unlit: float = 1.05  ## x plain white writing (name tags are part of the 3D picture)
@export_range(1.0, 1.3, 0.01) var over_white: float = 1.1  ## x the whitest thing in the map's light
@export_range(0.0, 1.0, 0.05) var sky_share: float = 0.3  ## of the sky's light that falls on it as well
@export_range(0.05, 1.0, 0.05) var least_room: float = 0.2  ## less between threshold and limit: no glow on this map
@export_group("How")
@export_range(0.0, 4.0, 0.05) var intensity: float = 1.6
@export var levels: Array[float] = [0.0, 1.0, 0.7, 0.45, 0.3]  ## weight of each; GraphicsPreset.bloom_passes says how many run
@export_group("Lamps (Halo)")
@export var halo_day := Vector2(0.2, 0.7)  ## strength of lamps that are on, of brake lamps and pickups
@export var halo_night := Vector2(0.6, 1.0)
@export var day_from: float = 1.6  ## the whitest thing's light: day from here...
@export var night_to: float = 0.6  ## ...night below this
@export_range(0.0, 0.02, 0.0005) var halo_reach: float = 0.006  ## m of radius per m away: far lamps stay a point of light
@export_range(0.0, 2.0, 0.05) var halo_fog: float = 0.7  ## how fast fog swallows them, against everything else
@export var head_color := Color(0.86, 0.94, 1.0)
@export var tail_color := Color(1.0, 0.07, 0.03)
@export var head_radius: float = 0.55  ## m, on a full-size car
@export var tail_radius: float = 0.42
@export_group("Energy of things that glow (2 to 6)")
@export_range(2.0, 6.0, 0.1) var flame: float = 3.0  ## nitro, boost and backfires
@export_range(2.0, 6.0, 0.1) var crate: float = 4.0
@export_range(2.0, 6.0, 0.1) var bait_crate: float = 2.9  ## a dimmer frame gives the fake away
@export_range(2.0, 6.0, 0.1) var token: float = 4.0  ## the shield's
@export_range(2.0, 6.0, 0.1) var bolt: float = 2.0

static var forced: bool = false  ## the speed test measures the glow by day too
static var sent := Vector4.ZERO  ## shader global `halo` as last sent
static var _values: Bloom

static func values() -> Bloom:
	if _values == null:
		_values = load("res://data/bloom.tres")
	return _values

## How bright the whitest thing standing in this map's light is.
static func white_light(theme: MapTheme) -> float:
	return theme.white * (theme.sun_energy + (0.0 if theme.night else theme.ambient_energy * values().sky_share))

## Every environment is told once how bright white gets in it, after FilmTone.dress...
static func dress(env: Environment, white: float) -> void:
	env.set_meta(&"bloom", white)
	apply(env, GraphicsSettings.current)

## ...and again whenever its exposure or the player's graphics change.
static func apply(env: Environment, p: GraphicsPreset) -> void:
	if not env.has_meta(&"bloom"):
		return
	var v := values()
	var exposure := env.tonemap_exposure
	var from := maxf(v.threshold, exposure * maxf(v.over_unlit, float(env.get_meta(&"bloom")) * v.over_white))
	var room := FilmTone.RANGE * exposure - from
	env.glow_enabled = (p == null or p.glow) and (room >= v.least_room or forced)
	env.glow_hdr_threshold = from
	env.glow_hdr_scale = maxf(room, v.least_room)
	env.glow_bloom = 0.0
	env.glow_intensity = v.intensity
	env.glow_normalized = true  # fewer passes: less far, not less bright
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for i in LEVELS:
		env.set_glow_level(i, v.levels[i] if i < v.levels.size() and (p == null or i < p.bloom_passes) else 0.0)

## How strongly lamps shine: steady ones, brake lamps and pickups, least radius per metre, fog per metre.
static func halo_of(white: float, fog: float = 0.0) -> Vector4:
	var v := values()
	var s := v.halo_night.lerp(v.halo_day, clampf(inverse_lerp(v.night_to, v.day_from, white), 0.0, 1.0))
	return Vector4(s.x, s.y, v.halo_reach, fog * v.halo_fog)

## The world on the screen decides (another may be built while this one is driven).
static func live(env: Environment) -> void:
	sent = halo_of(float(env.get_meta(&"bloom", 0.0)), env.fog_density if env.fog_enabled else 0.0)
	RenderingServer.global_shader_parameter_set(&"halo", sent)
