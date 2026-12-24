class_name RedlineWear
extends RefCounted
## What a race did to a car's body (looks only): the few worst dents, scraped paint on either side, and the
## dirt of the road. The shaders bend paint, trim and glass by the same dents (wear.gdshaderinc).

const RULES: RedlineVisualRules = preload("res://data/redline/car_visual.tres")
const MOST := 4  ## dents the shaders look at
const DENTS: Array[StringName] = [&"dent_0", &"dent_1", &"dent_2", &"dent_3"]

var dents: Array[Vector4] = []  ## where (the car's own space), and how deep (m)
var scrapes: Vector2 = Vector2.ZERO  ## 0..1 left and right
var dirt: float = 0.0  ## 0..1
var _shown_dirt: float = 0.0
var _new: bool = true

## Metres a hit of `speed` m/s pushes the body in.
func depth_of(speed: float) -> float:
	return clampf((speed - RULES.dent_from) * RULES.dent_per_speed, 0.0, RULES.dent_max)

func hit(at: Vector3, speed: float) -> void:
	var deep := depth_of(speed)
	if deep <= 0.0:
		return
	_new = true
	var least := 0
	for i in dents.size():
		var d := dents[i]
		if Vector3(d.x, d.y, d.z).distance_to(at) < RULES.dent_join:
			d.w = minf(RULES.dent_max, d.w + deep * RULES.dent_again)
			dents[i] = d
			return
		if d.w < dents[least].w:
			least = i
	var made := Vector4(at.x, at.y, at.z, deep)
	if dents.size() < MOST:
		dents.append(made)
	elif dents[least].w < deep:
		dents[least] = made

## Paint rubbed off one side (+1 right, -1 left).
func scrape(side: float, amount: float) -> void:
	if side < 0.0:
		scrapes.x = minf(1.0, scrapes.x + amount)
	elif side > 0.0:
		scrapes.y = minf(1.0, scrapes.y + amount)
	_new = true

## `metres` further down the road; `wet` 0..1 washes the dirt off again.
func drive(metres: float, wet: float) -> void:
	var to := lerpf(1.0, RULES.dirt_wet, wet)
	var over := RULES.dirt_metres if to > dirt else RULES.wash_metres
	dirt = move_toward(dirt, to, metres / over)
	if absf(dirt - _shown_dirt) > RULES.dirt_step:
		_new = true

func clear() -> void:
	dents.clear()
	scrapes = Vector2.ZERO
	dirt = 0.0
	_new = true

func is_worn() -> bool:
	return not dents.is_empty() or scrapes != Vector2.ZERO or dirt > 0.0

## Tell the shaders, if anything changed since the last time.
func show_on(meshes: Array[MeshInstance3D]) -> void:
	if not _new:
		return
	_new = false
	_shown_dirt = dirt
	for mi in meshes:
		for k in MOST:
			mi.set_instance_shader_parameter(DENTS[k], dents[k] if k < dents.size() else Vector4.ZERO)
		mi.set_instance_shader_parameter(&"wear", Vector4(scrapes.x, scrapes.y, dirt, 0.0))
