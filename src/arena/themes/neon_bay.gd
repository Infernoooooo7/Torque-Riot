extends RefCounted
## Neon Bay, REDLINE's own world, round a RIOT arena: src/arena/city/neon_bay_yard.gd.

const WORLD := preload("res://src/arena/city/neon_bay_yard.gd")

static func dress(arena: GreyboxArena, theme: MapTheme) -> Dictionary:
	var w := WORLD.new()
	return w.raise(YardFrame.new(arena, theme as RedlineWorldLook, w))
