class_name GarageOptions
extends Resource
## Cosmetic choices offered in the Garage (SPEC §9). Indices are what is saved and sent over LAN.
## Typed Arrays, not Packed*Array: exported builds lost PackedStringArray/PackedColorArray values
## of these resources (Godot 4.7.2; see tests/unit/test_export_presets.gd).

@export var paint_names: Array[String] = []
@export var paints: Array[Color] = []
@export var decal_names: Array[String] = []  ## index 0 = no decal
@export var finish_names: Array[String] = []  ## paint finish (0.13.1)
@export var finish_metallic: Array[float] = []
@export var finish_roughness: Array[float] = []
@export var finish_clearcoat: Array[float] = []  ## 0 = no clear coat
@export var finish_flake: Array[float] = []  ## metallic flake normal strength (0.14.2); 0 = none
@export var lacquer_metal: Array[float] = []  ## 2.1: the same finishes on a REDLINE car's paint; < 0 = by the colour
@export var lacquer_rough: Array[float] = []
@export var lacquer_depth: Array[float] = []  ## strength of the reflection
@export var lacquer_flake: Array[float] = []
@export var rim_names: Array[String] = []  ## 1.0.3; index 0 = Stock (the car's own rims)
@export var rim_colors: Array[Color] = []
@export var rim_metallic: Array[float] = []
@export var rim_roughness: Array[float] = []
@export var caliper_names: Array[String] = []  ## 1.0.3; index 0 = Stock
@export var caliper_colors: Array[Color] = []
@export var horn_names: Array[String] = []
@export var horn_sounds: Array[String] = []  ## SfxSynth clip names
@export var max_name_length: int = 16

func paint(i: int) -> Color:
	return paints[posmod(i, paints.size())]

const CARS: CarRoster = preload("res://data/cars.tres")

## Clamp a look received over LAN to valid indices.
func sanitize(look: Variant) -> Dictionary:
	var d: Dictionary = look if look is Dictionary else {}
	var out := {"paint": posmod(int(d.get("paint", 0)), paints.size()),
		"decal": posmod(int(d.get("decal", 0)), decal_names.size()),
		"horn": posmod(int(d.get("horn", 0)), horn_sounds.size()),
		"car": posmod(int(d.get("car", 0)), CARS.count()),
		"finish": posmod(int(d.get("finish", 0)), finish_names.size()),
		"rim": posmod(int(d.get("rim", 0)), rim_names.size()),
		"caliper": posmod(int(d.get("caliper", 0)), caliper_names.size())}
	if d.has(RedlineCars.LOOK_KEY):  # 2.0: the player's REDLINE car and upgrades
		out[RedlineCars.LOOK_KEY] = RedlineCars.sanitize_look(d[RedlineCars.LOOK_KEY])
	return out

## Set a car paint material to finish `i` (metallic, roughness, clear coat).
func apply_finish(m: StandardMaterial3D, i: int) -> void:
	var f := posmod(i, finish_names.size())
	m.metallic = finish_metallic[f]
	m.roughness = finish_roughness[f]
	m.clearcoat_enabled = finish_clearcoat[f] > 0.0
	m.clearcoat = finish_clearcoat[f]

## The same finish on a REDLINE car's paint (2.1).
func apply_lacquer(m: ShaderMaterial, i: int) -> void:
	var f := posmod(i, finish_names.size())
	if lacquer_metal[f] >= 0.0:
		m.set_shader_parameter(&"metal", lacquer_metal[f])
	m.set_shader_parameter(&"gloss_rough", lacquer_rough[f])
	m.set_shader_parameter(&"lacquer", lacquer_depth[f])
	m.set_shader_parameter(&"flake", lacquer_flake[f])

func flake(i: int) -> float:
	return finish_flake[posmod(i, finish_flake.size())] if not finish_flake.is_empty() else 0.0

## Default look for bots (and karts spawned without one): varied paint, no decal.
func bot_look(kart_id: int) -> Dictionary:
	return {"paint": posmod(kart_id + 1, paints.size()), "decal": 0, "horn": posmod(kart_id, horn_sounds.size()),
		"car": posmod(kart_id * 3 + 1, CARS.count()),  # bots show off the roster
		"finish": posmod(kart_id, finish_names.size()),
		"rim": posmod(kart_id * 3, rim_names.size()), "caliper": posmod(kart_id * 5 + 1, caliper_names.size())}

const CALIPER_METALLIC := 0.3
const CALIPER_ROUGHNESS := 0.4
static var _rim_mats: Dictionary = {}
static var _caliper_mats: Dictionary = {}

## Shared material for rim choice `i` (null = Stock: keep the car's own).
func rim_material(i: int) -> StandardMaterial3D:
	var r := posmod(i, rim_names.size())
	if r == 0:
		return null
	if not _rim_mats.has(r):
		var m := StandardMaterial3D.new()
		m.resource_name = "rim_" + rim_names[r]
		m.albedo_color = rim_colors[r]
		m.metallic = rim_metallic[r]
		m.roughness = rim_roughness[r]
		m.vertex_color_use_as_albedo = true  # the model's own shade
		_rim_mats[r] = m
	return _rim_mats[r]

## Shared material for caliper choice `i` (null = Stock).
func caliper_material(i: int) -> StandardMaterial3D:
	var c := posmod(i, caliper_names.size())
	if c == 0:
		return null
	if not _caliper_mats.has(c):
		var m := StandardMaterial3D.new()
		m.resource_name = "caliper_" + caliper_names[c]
		m.albedo_color = caliper_colors[c]
		m.metallic = CALIPER_METALLIC
		m.roughness = CALIPER_ROUGHNESS
		m.vertex_color_use_as_albedo = true
		_caliper_mats[c] = m
	return _caliper_mats[c]

func horn(i: int) -> String:
	return horn_sounds[posmod(i, horn_sounds.size())]
