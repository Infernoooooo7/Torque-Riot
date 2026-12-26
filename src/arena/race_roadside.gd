class_name RaceRoadside
extends RoadsidePlace
## A RIOT circuit, as Roadside sees it: flat ground behind the walls.

const PIECE := 150.0  ## m: a lap is short, so a few long pieces
const KEEP_OFF := 2.6  ## m round the grid and the crates
const EDGE := 2.0  ## m from the end of the map

var t: RaceTrack
var _built: Callable  ## the map's own (place, m) -> bool, or none
var _off: PackedVector3Array = []  ## (x, z, m): stand, grid, crates, cover
var _wall: float = 0.0
var _half: float = 0.0

func _init(track: RaceTrack, built_on: Callable = Callable()) -> void:
	t = track
	_built = built_on
	_wall = t.track_def.road_width * 0.5 + t.track_def.runoff + RaceTrack.BARRIER_THICKNESS
	_half = t.tiles * t.tile_size * 0.5 - EDGE
	for p in Array(t.get_spawn_points()) + Array(t.get_crate_points()):
		_off.append(Vector3(p.x, p.z, KEEP_OFF))
	for kind: String in ["Container", "FloodPole"]:
		for b in ThemeKit.bodies(t, kind):
			_off.append(Vector3(b.position.x, b.position.z, 3.6 if kind == "Container" else 1.2))
	var stand := t.find_child("Grandstand", false, false)
	if stand != null:
		for c: Vector3 in stand.get_meta("footprint", []):
			_off.append(Vector3(c.x, c.z, 3.4))

func look() -> RoadsideSet:
	return RoadsideSet.of("race_%s" % t.theme.id)

func length() -> float:
	return t.path.length

func chunk() -> float:
	return PIECE

func ground(s: float, side: float, out: float) -> Vector3:
	var p := t.path.pos_at(s) + t.path.right_at(t.path.index_at(s)) * side * (_wall + out)
	return Vector3.INF if maxf(absf(p.x), absf(p.z)) > _half else Vector3(p.x, 0.0, p.z)

func heading(s: float) -> float:
	return t.path.heading_at(s)

func is_clear(p: Vector3, r: float) -> bool:
	for q in _off:
		if Vector2(q.x - p.x, q.y - p.z).length() < q.z + r:
			return false
	if _built.is_valid() and _built.call(p, r):
		return false
	return t._clear_of_road(p, RaceTrack.BARRIER_THICKNESS + r + Roadside.OFF_WALL * 0.5)
