class_name SurfaceValues
extends Resource
## How rough, bumpy and weathered things are in both games: data/surfaces.tres, sent to every shader at once (globals
## surf_road, surf_detail, surf_relief and surf_noise in project.godot). Lower roughness = more of a mirror.

## The one noise picture (graphics brief, effect 6; tools/textures/bake_noise.py). In the shaders: noise.gdshaderinc.
const NOISE: Texture2D = preload("res://assets/textures/noise/noise.png")

@export_group("Road")
@export var dry_asphalt := Vector2(0.8, 0.95)  ## polished stones .. open grain
@export_range(0.1, 0.5, 0.01) var wet_rough: float = 0.28  ## a film of water
@export_range(0.05, 0.3, 0.01) var puddle_rough: float = 0.1
@export_group("Paint")
@export var coat_rough := Vector2(0.05, 0.15)  ## clean clear coat .. smudged
@export_range(0.0, 1.0, 0.05) var smudges: float = 0.6
@export_range(0.05, 2.0, 0.05) var smudge_scale: float = 0.45  ## per metre

@export_group("Relief")
@export_range(0.5, 1.0, 0.05) var relief: float = 1.0  ## of every normal map
@export_range(0.5, 1.0, 0.05) var fine_relief: float = 0.6  ## the asphalt's second, finer layer
@export_range(5.0, 15.0, 0.5) var fine_until: float = 15.0  ## m from the eye where that is gone
@export_range(0.0, 0.1, 0.002) var panel_relief: float = 0.03  ## how much a car's lacquer bends what it mirrors

@export_group("Weathering")
@export_range(0.1, 0.15, 0.01) var color_swing: float = 0.13  ## how much lighter and darker patches of a surface are
@export_range(0.1, 0.2, 0.01) var rough_swing: float = 0.2  ## from the smoothest to the roughest patch
@export_range(0.0, 1.0, 0.05) var dirt: float = 0.6  ## at the feet of walls and the edges of roads
@export_range(0.0, 1.0, 0.05) var cracks: float = 0.75  ## how dark, where the ground is worn

static var sent_noise := Vector4.ZERO  ## surf_noise as last sent
static var sent_relief := Vector4.ZERO  ## surf_relief as last sent
static var sent := Vector4.ZERO  ## surf_detail as last sent
static var _shared: SurfaceValues

static func shared() -> SurfaceValues:
	if _shared == null:
		_shared = load("res://data/surfaces.tres")
	return _shared

static func apply(p: GraphicsPreset) -> void:
	var v := shared()
	var on := p.surface_maps
	sent = Vector4(1.0 if on else 0.0, v.smudges if on else 0.0, v.smudge_scale, v.coat_rough.y)
	RenderingServer.global_shader_parameter_set(&"surf_detail", sent)
	var fine := p.normal_detail >= 2
	sent_relief = Vector4(v.relief if p.normal_detail >= 1 else 0.0, v.fine_relief if fine else 0.0, v.fine_until, v.panel_relief if fine else 0.0)
	RenderingServer.global_shader_parameter_set(&"surf_relief", sent_relief)
	var worn := 1.0 if p.weathering else 0.0
	sent_noise = Vector4(v.color_swing, v.rough_swing * worn, v.dirt * worn, v.cracks * worn)
	RenderingServer.global_shader_parameter_set(&"surf_noise", sent_noise)
	RenderingServer.global_shader_parameter_set(&"surf_road", Vector4(v.dry_asphalt.x, v.dry_asphalt.y, v.wet_rough, v.puddle_rough))
