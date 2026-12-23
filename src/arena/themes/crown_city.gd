extends RefCounted
## Crown City, REDLINE's own world, round a RIOT arena: src/arena/city/crown_city_yard.gd.

const WORLD := preload("res://src/arena/city/crown_city_yard.gd")

static func dress(arena: GreyboxArena, theme: MapTheme) -> Dictionary:
	var w := WORLD.new()
	return w.raise(YardFrame.new(arena, theme as RedlineWorldLook, w))
