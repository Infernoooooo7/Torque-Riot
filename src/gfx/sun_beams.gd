class_name SunBeams
extends Resource
## Where sunlight falls through a gap onto a REDLINE road (graphics brief, effect 9): found once in the baked shade
## (tools/gfx/find_beams.tscn, after tools/gfx/bake_sun.tscn), so a shaft of light always ends on a patch of light.

@export var spots: Dictionary[String, Array] = {}  ## "world_hour" -> Array[Vector2]: from, to in shares of the lap

static var _values: SunBeams

static func of(world: String, hour: String) -> Array[Vector2]:
	if _values == null:
		_values = load("res://data/redline/sun_beams.tres")
	var out: Array[Vector2] = []
	out.assign(_values.spots.get("%s_%s" % [world, hour], []))
	return out
