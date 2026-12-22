class_name RacingLine
extends RefCounted
## The fast way round a circuit: offsets from the centreline that bend the path as little as the road's
## width allows (out-in-out), solved coarse to fine so long corners are found as well as short ones.

const LEVELS: Array[int] = [32, 16, 8, 4]  ## samples between nodes, coarse to fine
const SWEEPS := 80
const RADIUS_SPAN := 6  ## samples either side a radius is measured over
const MAX_SPEED := 140.0  ## m/s: "as fast as you like"

var offsets: PackedFloat32Array = []  ## m right of the centreline, per path sample
var points: PackedVector3Array = []
var radii: PackedFloat32Array = []  ## m, per path sample

func _init(path: TrackPath, margin: float) -> void:
	var n := path.count()
	offsets.resize(n)
	for every in LEVELS:
		_relax(path, every, margin)
	_ease(path, margin)
	for i in n:
		points.append(path.positions[i] + path.across_at(i) * offsets[i])
	for i in n:
		var a := points[posmod(i - RADIUS_SPAN, n)]
		var b := points[i]
		var c := points[(i + RADIUS_SPAN) % n]
		var area := absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) * 0.5
		radii.append(INF if area < 0.01 else a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (4.0 * area))

const EASE := 12  ## samples either side: rounds off where the line meets its limits
const EASE_PASSES := 2

func _ease(path: TrackPath, margin: float) -> void:
	var n := path.count()
	for _p in EASE_PASSES:
		var sum := 0.0
		var src := offsets.duplicate()
		for o in range(-EASE, EASE + 1):
			sum += src[posmod(o, n)]
		for i in n:
			offsets[i] = sum / (EASE * 2 + 1)
			sum += src[(i + EASE + 1) % n] - src[posmod(i - EASE, n)]
	for i in n:
		var half := path.width_at(i) * 0.5 - margin
		offsets[i] = clampf(offsets[i], -half, half)

func _relax(path: TrackPath, every: int, margin: float) -> void:
	var n := path.count()
	var m := n / every
	var at := PackedInt32Array()
	var c := PackedVector2Array()
	var r := PackedVector2Array()
	var e := PackedFloat32Array()
	var lim := PackedFloat32Array()
	var p := PackedVector2Array()
	for k in m:
		var i := k * n / m
		at.append(i)
		c.append(Vector2(path.positions[i].x, path.positions[i].z))
		var rt := path.right_at(i)
		r.append(Vector2(rt.x, rt.z))
		e.append(offsets[i])
		lim.append(maxf(0.0, path.width_at(i) * 0.5 - margin))
		p.append(c[k] + r[k] * e[k])
	for _s in SWEEPS:
		for k in m:
			var want := (4.0 * (p[(k - 1 + m) % m] + p[(k + 1) % m]) - p[(k - 2 + m) % m] - p[(k + 2) % m]) / 6.0
			e[k] = clampf((want - c[k]).dot(r[k]), -lim[k], lim[k])
			p[k] = c[k] + r[k] * e[k]
	for k in m:  # back to every sample, eased between nodes
		var from := at[k]
		var to := at[(k + 1) % m] if k < m - 1 else n
		for i in range(from, to):
			offsets[i] = cubic_interpolate(e[k], e[(k + 1) % m], e[(k - 1 + m) % m], e[(k + 2) % m], float(i - from) / (to - from))
			var half := path.width_at(i) * 0.5 - margin
			offsets[i] = clampf(offsets[i], -half, half)

## The speed (m/s) a car that holds `lateral_g` sideways can carry at sample `i`; banking helps.
func speed(path: TrackPath, i: int, lateral_g: float) -> float:
	var k := posmod(i, radii.size())
	if radii[k] == INF:
		return MAX_SPEED
	var lean := tan(deg_to_rad(path.bank_at(k))) * signf(path.curvatures[k] if path.is_3d else 0.0)
	return minf(MAX_SPEED, sqrt(9.81 * radii[k] * maxf(0.2, lateral_g + lean) / maxf(0.2, 1.0 - lateral_g * lean * 0.5)))
