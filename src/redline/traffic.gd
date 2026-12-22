class_name RedlineTraffic
extends RefCounted
## Where every car is along and across the road this tick, worked out once and read by all rivals.

const LOST := 45.0  ## m from the road: look for the nearest road again

var line: RedlineRaceLine
var cars: Array[RedlineCar] = []
var ids: PackedInt32Array = []
var idx: PackedInt32Array = []  ## nearest path sample
var s: PackedFloat32Array = []  ## m from the start line
var lat: PackedFloat32Array = []  ## m right of the centre
var speed: PackedFloat32Array = []  ## m/s along the road
var side: PackedFloat32Array = []  ## m/s to the right
var human: PackedByteArray = []
var _tick: int = -1
var _slot: Dictionary = {}  ## kart_id -> index here

func _init(p_line: RedlineRaceLine) -> void:
	line = p_line

func slot(kart_id: int) -> int:
	return _slot.get(kart_id, -1)

## Work everything out again on the next update (timing).
func forget_tick() -> void:
	_tick = -1

func update(session: MatchSession, tick: int) -> void:
	if tick == _tick:
		return
	_tick = tick
	if ids.size() != session.karts.size() or not _same(session):
		_bind(session)
	var path := line.path
	var pts := path.positions
	var n := pts.size()
	for k in cars.size():
		var p := cars[k].get_kart_position()
		var i := idx[k]
		var near := pts[i].distance_squared_to(p) if i >= 0 else INF
		while i >= 0:  # a car passes a sample or two per tick: walk along to the nearest
			var j := i + 1 if i + 1 < n else 0
			var d2 := pts[j].distance_squared_to(p)
			if d2 >= near:
				j = i - 1 if i > 0 else n - 1
				d2 = pts[j].distance_squared_to(p)
				if d2 >= near:
					break
			i = j
			near = d2
		if near > LOST * LOST:
			i = path.closest(p)  # the first look, or set down somewhere else entirely
		idx[k] = i
		var d := path.dirs[i]
		var r := line.rights[i]
		var off := p - pts[i]
		s[k] = path.dists[i] + off.dot(d)
		lat[k] = off.dot(r)
		var v := cars[k].get_velocity()
		speed[k] = v.dot(d)
		side[k] = v.dot(r)

func _same(session: MatchSession) -> bool:
	for k in ids.size():
		if session.karts.get(ids[k]) != cars[k]:
			return false
	return true

func _bind(session: MatchSession) -> void:
	cars.clear()
	ids.clear()
	_slot.clear()
	for id: int in session.karts:
		_slot[id] = ids.size()
		ids.append(id)
		cars.append(session.karts[id] as RedlineCar)
	var n := ids.size()
	idx.resize(n)
	idx.fill(-1)
	s.resize(n)
	lat.resize(n)
	speed.resize(n)
	side.resize(n)
	human.resize(n)
	for k in n:
		human[k] = 0 if session.owners.get(ids[k], MatchSession.BOT_OWNER) == MatchSession.BOT_OWNER else 1

## m from car a forward to car b along the loop, -length/2..length/2.
func ahead(a: int, b: int) -> float:
	var l := line.path.length
	return fposmod(s[b] - s[a] + l * 0.5, l) - l * 0.5
