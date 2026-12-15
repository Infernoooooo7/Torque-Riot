class_name RaceTiming
extends RefCounted
## 1.0.14: race intervals and lap splits, worked out on each screen from the cars it shows (host and LAN
## clients alike, presentation only). Timing points every STEP metres along the circuit: the gap between
## two cars is the difference in when they passed the last point both have passed.

const STEP := 10.0  ## m between timing points
const WRAP := 30.0  ## m either side of the start line: a jump across it is a lap (or a lap undone)
const JUST_CROSSED := 2.0  ## s: no lap is this short

var clock: float = 0.0  ## s, this screen's race clock (advanced by update)
var splits: Dictionary = {}  ## kart_id -> PackedFloat32Array, lap time at each timing point of the lap
var completed: Dictionary = {}  ## kart_id -> the splits of its last finished lap
var _hint: Dictionary = {}  ## kart_id -> nearest centreline sample
var _s: Dictionary = {}  ## kart_id -> arc length from the start line
var _lap: Dictionary = {}  ## kart_id -> laps begun (-1 on the grid, behind the line)
var _point: Dictionary = {}  ## kart_id -> timing point the car is at now
var _times: Dictionary = {}  ## kart_id -> {timing point: clock}
var _lap_start: Dictionary = {}  ## kart_id -> clock at its last forward crossing of the line

## Advance the clock and read where every car is (call once per frame while the race runs).
func update(path: TrackPath, karts: Dictionary, delta: float) -> void:
	clock += delta
	for id: int in karts:
		var k := karts[id] as Kart
		if k == null or k.disabled:
			continue
		var idx := path.closest(k.get_kart_position(), int(_hint.get(id, -1)))
		_hint[id] = idx
		observe(id, path.dist_of(idx), path.length)

## One reading of a car's arc length `s` along a circuit `length` long.
func observe(id: int, s: float, length: float) -> void:
	if not _s.has(id):
		_s[id] = s
		_lap[id] = -1 if s > length * 0.5 else 0
		_point[id] = floori((int(_lap[id]) * length + s) / STEP)
		_times[id] = {}
		splits[id] = PackedFloat32Array()
		return
	var prev := float(_s[id])
	if prev > length - WRAP and s < WRAP:
		_lap[id] = int(_lap[id]) + 1
		_lap_start[id] = clock
		completed[id] = splits[id]
		splits[id] = PackedFloat32Array()
	elif prev < WRAP and s > length - WRAP:
		_lap[id] = int(_lap[id]) - 1
	_s[id] = s
	var p := floori((int(_lap[id]) * length + s) / STEP)
	var times: Dictionary = _times[id]
	if p > int(_point[id]):
		for q in range(int(_point[id]) + 1, p + 1):
			times[q] = clock
		if _lap_start.has(id):
			var arr: PackedFloat32Array = splits[id]
			var in_lap := floori(s / STEP)
			while arr.size() <= in_lap:
				arr.append(clock - float(_lap_start[id]))
			splits[id] = arr
	_point[id] = p  # also when it went back (respawned): the points ahead are timed again

## Seconds car `a` is behind car `b` (negative: ahead), at the last timing point both have passed.
## NAN when not known yet.
func gap(a: int, b: int) -> float:
	if not (_point.has(a) and _point.has(b)):
		return NAN
	var p := mini(int(_point[a]), int(_point[b]))
	var ta: Dictionary = _times[a]
	var tb: Dictionary = _times[b]
	if not (ta.has(p) and tb.has(p)):
		return NAN
	return float(ta[p]) - float(tb[p])

## The splits of the lap a car just finished: the timing may see the line a frame before or after the
## host's lap event, so whichever lap is this side of it.
func finished_lap_splits(id: int) -> PackedFloat32Array:
	if _lap_start.has(id) and clock - float(_lap_start[id]) < JUST_CROSSED and completed.has(id):
		return completed[id]
	return splits.get(id, PackedFloat32Array())

## Seconds up (negative) or down on a best lap's splits at the last timing point this lap. NAN if unknown.
func lap_delta(id: int, best: PackedFloat32Array) -> float:
	var arr: PackedFloat32Array = splits.get(id, PackedFloat32Array())
	var i := arr.size() - 1
	if i < 0 or i >= best.size():
		return NAN
	return arr[i] - best[i]
