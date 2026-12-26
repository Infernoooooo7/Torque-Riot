class_name RoadsideSet
extends Resource
## What grows and lies beside the roads of one place: data/roadside/<world or map>.tres. The seed alone decides the
## layout, so every phone in a race has the same one.

@export var layout_seed: int = 1
@export var kinds: Array[RoadsideKind] = []
@export_range(0.0, 1.0, 0.05) var snow: float = 0.0  ## lying on top of everything
@export var snow_line: float = 10000.0  ## m: higher up there is snow on everything
@export_range(0.0, 1.0, 0.05) var wetness: float = 0.0  ## never drier than this
@export_range(0.3, 3.0, 0.05) var plant_gain: float = 1.0  ## the plants' brightness against the ground they stand on
@export_range(0.0, 1.0, 0.05) var glow_through: float = 0.35  ## light through their leaves
@export_range(0.0, 1.0, 0.05) var shine: float = 0.0  ## things that give off light of their own (coral, crystals)

static func of(place: String) -> RoadsideSet:
	var file := "res://data/roadside/%s.tres" % place
	return load(file) as RoadsideSet if ResourceLoader.exists(file) else null
