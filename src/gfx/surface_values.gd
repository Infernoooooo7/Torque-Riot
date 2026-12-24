class_name SurfaceValues
extends Resource
## How rough things are in both games: data/surfaces.tres, sent to every shader at once (globals surf_road and
## surf_detail in project.godot). Lower = more of a mirror.

@export_group("Road")
@export var dry_asphalt := Vector2(0.8, 0.95)  ## polished stones .. open grain
@export_range(0.1, 0.5, 0.01) var wet_rough: float = 0.28  ## a film of water
@export_range(0.05, 0.3, 0.01) var puddle_rough: float = 0.1
@export_group("Paint")
@export var coat_rough := Vector2(0.05, 0.15)  ## clean clear coat .. smudged
@export_range(0.0, 1.0, 0.05) var smudges: float = 0.6
@export_range(0.05, 2.0, 0.05) var smudge_scale: float = 0.45  ## per metre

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
	RenderingServer.global_shader_parameter_set(&"surf_road", Vector4(v.dry_asphalt.x, v.dry_asphalt.y, v.wet_rough, v.puddle_rough))
