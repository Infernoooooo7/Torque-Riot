class_name GarageOptions
extends Resource
## Cosmetic choices offered in the Garage (SPEC §9). Indices are what is saved and sent over LAN.
## Typed Arrays, not Packed*Array: exported builds lost PackedStringArray/PackedColorArray values
## of these resources (Godot 4.7.2; see tests/unit/test_export_presets.gd).

@export var paint_names: Array[String] = []
@export var paints: Array[Color] = []
@export var decal_names: Array[String] = []  ## index 0 = no decal
@export var horn_names: Array[String] = []
@export var horn_sounds: Array[String] = []  ## SfxSynth clip names
@export var max_name_length: int = 16

func paint(i: int) -> Color:
	return paints[posmod(i, paints.size())]

const CARS: CarRoster = preload("res://data/cars.tres")

## Clamp a look received over LAN to valid indices.
func sanitize(look: Variant) -> Dictionary:
	var d: Dictionary = look if look is Dictionary else {}
	return {"paint": posmod(int(d.get("paint", 0)), paints.size()),
		"decal": posmod(int(d.get("decal", 0)), decal_names.size()),
		"horn": posmod(int(d.get("horn", 0)), horn_sounds.size()),
		"car": posmod(int(d.get("car", 0)), CARS.count())}

## Default look for bots (and karts spawned without one): varied paint, no decal.
func bot_look(kart_id: int) -> Dictionary:
	return {"paint": posmod(kart_id + 1, paints.size()), "decal": 0, "horn": posmod(kart_id, horn_sounds.size()),
		"car": posmod(kart_id * 3 + 1, CARS.count())}  # bots show off the roster

func horn(i: int) -> String:
	return horn_sounds[posmod(i, horn_sounds.size())]
