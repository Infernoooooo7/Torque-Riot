class_name RedlineCars
## The REDLINE car list and the car choice sent over LAN. Data only: GarageOptions (and through it
## every kart script) refers to this, so it must never refer to the match, karts or tracks.

const CAR_DIR := "res://data/redline/cars"
const LOOK_KEY := "redline"  ## the player's car inside the LAN look dictionary

static var _cars: Array[RedlineCarSpec] = []

## The .tres files of a folder, sorted by their `order`.
static func load_dir(dir: String) -> Array:
	var out: Array = []
	for f: String in ResourceLoader.list_directory(dir):  # also lists remapped files in exports
		if f.ends_with(".tres"):
			out.append(load(dir.path_join(f)))
	out.sort_custom(func(a: Resource, b: Resource) -> bool: return int(a.get("order")) < int(b.get("order")))
	return out

## Every car, by its LAN index (`order`).
static func cars() -> Array[RedlineCarSpec]:
	if _cars.is_empty():
		_cars.assign(load_dir(CAR_DIR))
	return _cars

## The same cars as a row to flick through: class by class, cheapest first.
static func showroom() -> Array[RedlineCarSpec]:
	var out := cars().duplicate()
	out.sort_custom(func(a: RedlineCarSpec, b: RedlineCarSpec) -> bool:
		var d := RedlineCarSpec.TIERS.find(a.tier) - RedlineCarSpec.TIERS.find(b.tier)
		return d < 0 or (d == 0 and a.price < b.price))
	return out

static func car(id: String) -> RedlineCarSpec:
	for c in cars():
		if str(c.id) == id:
			return c
	return cars()[0]

## A car choice made safe (LAN input is untrusted): {"car", "paint" (html), "levels"} and
## RedlineLivery's "livery", "second" (html) and "finish".
static func sanitize_look(v: Variant) -> Dictionary:
	var d: Dictionary = v if v is Dictionary else {}
	var spec := car(str(d.get("car", "")))
	var paint := str(d.get("paint", ""))
	var out := {"car": str(spec.id), "paint": paint if Color.html_is_valid(paint) else spec.default_paint.to_html(false),
		"levels": RedlineUpgrades.sanitize(d.get("levels", {}))}
	out.merge(RedlineLivery.clean(d))
	return out
