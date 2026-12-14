class_name CupDef
extends Resource
## A Cup (race mode, 0.12.1): races in order, each a circuit on a venue (map theme). Points from
## each race (ModeDef.race_points) add up; most points after the last race wins.

@export var id: StringName
@export var display_name: String
@export var order: int = 0  ## position in menus
@export var tracks: Array[String] = []  ## data/tracks/<id>.tres, in race order
@export var maps: Array[String] = []  ## the venue (map theme) of each race

func race_count() -> int:
	return mini(tracks.size(), maps.size())
