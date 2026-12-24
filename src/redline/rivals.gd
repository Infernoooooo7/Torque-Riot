class_name RedlineRivals
extends Resource
## The people you race in REDLINE: original characters with a favourite car, a paint and a way of
## driving (data/redline/rivals.tres). A race draws its field from its seed, so a rematch brings others.

@export var names: Array[String] = []
@export var cars: Array[String] = []  ## RedlineCars ids: the car they turn up in when the race doesn't say
@export var paints: Array[String] = []  ## html colours
@export var skill: Array[float] = []  ## 0..1: how close to the limit, how few mistakes
@export var aggression: Array[float] = []  ## 0..1: how small a gap they take, how they defend
@export var nitro: Array[float] = []  ## 0 = saves the tank for the long straight, 1 = burns it as it comes
@export var drift: Array[float] = []  ## 0..1: how readily they slide

static var _all: RedlineRivals

static func roster() -> RedlineRivals:
	if _all == null:
		_all = load("res://data/redline/rivals.tres") as RedlineRivals
	return _all

func count() -> int:
	return names.size()

func look(i: int) -> Dictionary:
	var l := {"car": cars[i], "paint": paints[i]}
	l.merge(RedlineLivery.rival(hash(names[i]), Color.html(paints[i])))
	return RedlineCars.sanitize_look(l)

## `n` rivals for a race: [{"rival": index, "name", "look"}, ...]. With a `field` (looks the career
## chose) they drive those cars, each given to someone who likes it if there is one; without, the
## field is drawn from the rivals whose own cars come closest to `rating` (0 = anybody).
func pick(n: int, race_seed: int, field: Array = [], rating: float = 0.0) -> Array[Dictionary]:
	var order: Array[int] = []
	for i in count():
		order.append(i)
	var rng := RandomNumberGenerator.new()
	rng.seed = race_seed
	for i in range(order.size() - 1, 0, -1):  # Fisher-Yates
		var j := rng.randi_range(0, i)
		var t := order[i]
		order[i] = order[j]
		order[j] = t
	var out: Array[Dictionary] = []
	if field.is_empty():
		if rating > 0.0:
			var off := {}
			for i in order:
				off[i] = absf(RedlineUpgrades.stats(RedlineCars.car(cars[i]), {}).rating - rating)
			order.sort_custom(func(a: int, b: int) -> bool: return off[a] < off[b] or (off[a] == off[b] and a < b))
		for k in mini(n, order.size()):
			out.append({"rival": order[k], "name": names[order[k]], "look": look(order[k])})
		return out
	for k in n:
		var l := RedlineCars.sanitize_look(field[k % field.size()])
		if order.is_empty():
			break
		var who := 0
		for o in order.size():
			if cars[order[o]] == l["car"]:
				who = o
				break
		var i: int = order.pop_at(who)
		out.append({"rival": i, "name": names[i], "look": l})
	return out
