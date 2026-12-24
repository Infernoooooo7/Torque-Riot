class_name SunShadow
extends Resource
## The sun's shadows in both games (graphics brief, effect 4), tuned in data/sun_shadow.tres. Near the eye they are
## real; on REDLINE's roads the shade of what stands still is baked for the whole lap (tools/gfx/bake_sun.tscn) and
## takes over where the real ones end.

const BAKED := "res://assets/textures/redline/sun/%s_%s.png"

@export_range(0.0, 0.3, 0.005) var bias: float = 0.05  ## more: no dark dots, but shadows come loose from things
@export_range(0.0, 4.0, 0.1) var normal_bias: float = 1.4  ## times a shadow map pixel, along the surface's own direction
@export_range(0.0, 3.0, 0.05) var blur: float = 0.9  ## more shows the filter's dots on the road
@export_range(0.05, 0.6, 0.01) var sharp_part: float = 0.27  ## share of the reach the first, finer cascade covers
@export_range(1.0, 1.34, 0.01) var fast_reach: float = 1.33  ## cars see further than karts: times the preset's distance
@export_range(0.5, 1.0, 0.01) var fade_from: float = 0.8  ## share of the reach where real shadows start to fade

static var _values: SunShadow

static func values() -> SunShadow:
	if _values == null:
		_values = load("res://data/sun_shadow.tres")
	return _values

## Metres from the eye that real shadows reach. `fast`: REDLINE.
static func reach(p: GraphicsPreset, fast: bool) -> float:
	return p.shadow_distance * (values().fast_reach if fast and p.shadow_cascades > 1 else 1.0)

static func apply(sun: DirectionalLight3D, p: GraphicsPreset, fast: bool) -> void:
	var v := values()
	var far := reach(p, fast)
	sun.shadow_enabled = p.moon_shadows
	sun.shadow_bias = v.bias
	sun.shadow_normal_bias = v.normal_bias
	sun.shadow_blur = v.blur
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if p.shadow_cascades > 1 else DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_split_1 = v.sharp_part
	sun.directional_shadow_blend_splits = p.shadow_cascades > 1
	sun.directional_shadow_max_distance = far
	sun.directional_shadow_fade_start = v.fade_from
	RenderingServer.global_shader_parameter_set(&"sun_far", Vector2(far * v.fade_from, far) if p.moon_shadows else Vector2(-1.0, 0.0))

static func hour_of(world: String, time: String) -> String:
	var own := load("res://data/redline/worlds/%s.tres" % world) as RedlineWorldLook
	return RedlineTime.OWN if RedlineTime.apply(own, time) == own else time  # that hour is its own

static func baked_path(world: String, hour: String) -> String:
	return BAKED % [world, hour]

## The lap's baked shade, or null (white: sun everywhere).
static func baked(world: String, time: String) -> Texture2D:
	var path := baked_path(world, hour_of(world, time)) if ResourceLoader.exists("res://data/redline/worlds/%s.tres" % world) else ""
	return load(path) as Texture2D if ResourceLoader.exists(path) else null
