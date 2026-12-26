class_name RedlineRoadside
extends RoadsidePlace
## A REDLINE circuit, as Roadside sees it.

const SPARE := 3.0  ## m past the widest barrier line: no thing is bigger round than this

var w: RedlineWorld
var _stands: Array[Transform3D] = []
var _road: Dictionary = {}  ## Vector2i -> PackedVector3Array of the road's samples: x, z, m to the barrier
var _cell: float = 1.0  ## m: a square and its neighbours hold all the road that can matter

func _init(world: RedlineWorld) -> void:
	w = world
	_index()
	for g in w.root.find_children("Grandstand*", "Node3D", false, false):
		_stands.append((g as Node3D).transform.affine_inverse())

func _index() -> void:
	for i in w.path.count():
		_cell = maxf(_cell, w.t.wall_line(i) + SPARE)
	for i in w.path.count():
		var p := w.path.positions[i]
		var key := Vector2i(floori(p.x / _cell), floori(p.z / _cell))
		var here: PackedVector3Array = _road.get(key, PackedVector3Array())
		here.append(Vector3(p.x, p.z, w.t.wall_line(i)))
		_road[key] = here

func _off_road(p: Vector3, r: float) -> bool:
	var c := Vector2i(floori(p.x / _cell), floori(p.z / _cell))
	for x in range(c.x - 1, c.x + 2):
		for z in range(c.y - 1, c.y + 2):
			var here: Variant = _road.get(Vector2i(x, z))
			if here == null:
				continue
			for q: Vector3 in here as PackedVector3Array:
				var m := q.z + r
				if (q.x - p.x) * (q.x - p.x) + (q.y - p.z) * (q.y - p.z) < m * m:
					return false
	return true

func look() -> RoadsideSet:
	return RoadsideSet.of(w.def.environment)

func length() -> float:
	return w.path.length

func ground(s: float, side: float, out: float) -> Vector3:
	return w.stand_on(fposmod(s, w.path.length), side, out)

func heading(s: float) -> float:
	return w.path.heading_at(s)

func paved(p: Vector3) -> bool:
	return w.paved_at(p)

func is_clear(p: Vector3, r: float) -> bool:
	if not _off_road(p, r + Roadside.OFF_WALL * 0.5) or w.built_on(p, r):
		return false
	for to_stand in _stands:
		var q := to_stand * p
		if absf(q.x) < RedlineWorld.STAND.x * 0.5 + 1.0 + r and q.z > -2.5 - r and q.z < RedlineWorld.TIERS * RedlineWorld.STAND.z + 1.5 + r:
			return false
	return true

func breathe() -> void:
	RedlineWorldAhead.breathe()
