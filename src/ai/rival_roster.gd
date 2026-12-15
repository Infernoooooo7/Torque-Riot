class_name RivalRoster
extends Resource
## 1.0.16: the bots' identities. Original characters (no real drivers), each with a signature car and
## paint job (data/bots/rivals.tres). A match draws its rivals from its seed, so the host and every LAN
## peer agree, and a new seed brings a different field.

@export var names: Array[String] = []
@export var cars: Array[String] = []  ## CarRoster ids
@export var paints: Array[int] = []
@export var finishes: Array[int] = []
@export var decals: Array[int] = []
@export var rims: Array[int] = []
@export var calipers: Array[int] = []
@export var horns: Array[int] = []

static var _roster: RivalRoster

static func get_roster() -> RivalRoster:
	if _roster == null:
		_roster = load("res://data/bots/rivals.tres") as RivalRoster
	return _roster

func count() -> int:
	return names.size()

## Garage look of rival i (the same keys as a player's).
func look(i: int) -> Dictionary:
	return {"paint": paints[i], "decal": decals[i], "horn": horns[i], "car": maxi(0, Prefs.GARAGE.CARS.index_of(cars[i])),
		"finish": finishes[i], "rim": rims[i], "caliper": calipers[i]}

## `n` different rivals for a match, shuffled by its seed.
func pick(n: int, match_seed: int) -> Array[int]:
	var order: Array[int] = []
	for i in count():
		order.append(i)
	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed
	for i in range(order.size() - 1, 0, -1):  # Fisher-Yates
		var j := rng.randi_range(0, i)
		var t := order[i]
		order[i] = order[j]
		order[j] = t
	return order.slice(0, mini(n, order.size()))
