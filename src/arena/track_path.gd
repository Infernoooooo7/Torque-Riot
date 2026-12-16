class_name TrackPath
extends RefCounted
## A TrackDef's centreline, resampled every `sample_step` metres by arc length (race mode, 0.12.0).
## Pure maths shared by the track builder, the race rules and the bots; same result on every peer.

const SUBSTEPS := 40  ## spline evaluations per control segment before arc-length resampling
const SEARCH_WINDOW := 60  ## samples either side of a hint that `closest` looks at
const WALK_MAX := 40  ## samples the downhill walk may take from a hint (1.0.25)
const WALK_TRUST := 1.5  ## road widths: a walk that ends nearer than this is the answer

var def: TrackDef
var length: float = 0.0
var positions: PackedVector3Array = []
var dirs: PackedVector3Array = []
var dists: PackedFloat32Array = []

func _init(p_def: TrackDef) -> void:
	def = p_def
	var dense := PackedVector3Array()
	var pts := def.points
	if def.reverse:  # same start point, the rest in the opposite order
		pts = PackedVector2Array([def.points[0]])
		for i in range(def.points.size() - 1, 0, -1):
			pts.append(def.points[i])
	var n := pts.size()
	for i in n:
		var p0 := pts[(i - 1 + n) % n]
		var p1 := pts[i]
		var p2 := pts[(i + 1) % n]
		var p3 := pts[(i + 2) % n]
		for k in SUBSTEPS:
			var q := _catmull(p0, p1, p2, p3, float(k) / SUBSTEPS)
			dense.append(Vector3(q.x, 0.0, q.y))
	dense.append(dense[0])
	var total := 0.0
	var cum := PackedFloat32Array([0.0])
	for i in range(1, dense.size()):
		total += dense[i].distance_to(dense[i - 1])
		cum.append(total)
	length = total
	var count := int(floor(length / def.sample_step))
	var j := 0
	for i in count:
		var s := float(i) * length / count
		while j < cum.size() - 2 and cum[j + 1] < s:
			j += 1
		var t := (s - cum[j]) / maxf(0.0001, cum[j + 1] - cum[j])
		positions.append(dense[j].lerp(dense[j + 1], t))
		dists.append(s)
	for i in positions.size():
		var d := positions[(i + 1) % positions.size()] - positions[(i - 1 + positions.size()) % positions.size()]
		dirs.append(d.normalized())

static func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

func count() -> int:
	return positions.size()

func wrap_s(s: float) -> float:
	return fposmod(s, length)

func index_at(s: float) -> int:
	return int(floor(wrap_s(s) / length * positions.size())) % positions.size()

func dist_of(i: int) -> float:
	return dists[posmod(i, positions.size())]

## Point on the centreline `s` metres from the start line (linear between samples).
func pos_at(s: float) -> Vector3:
	var w: float = wrap_s(s)
	var f: float = w / length * positions.size()
	var i := int(floor(f)) % positions.size()
	return positions[i].lerp(positions[(i + 1) % positions.size()], f - floor(f))

func dir_at(s: float) -> Vector3:
	return dirs[index_at(s)]

## Right-hand side of the road at sample i (driving direction).
func right_at(i: int) -> Vector3:
	return dirs[posmod(i, dirs.size())].cross(Vector3.UP).normalized()

## Signed distance from the centreline (+ right) of `p`, measured at sample i.
func lateral(p: Vector3, i: int) -> float:
	var d := p - positions[posmod(i, positions.size())]
	d.y = 0.0
	return d.dot(right_at(i))

## Nearest centreline sample to `p`. hint < 0: the whole loop; else only SEARCH_WINDOW samples either
## side of `hint`, so a kart is never matched to a different part of the track that passes nearby.
## 1.0.25: from a hint it first walks downhill along the centreline (a car moves under one sample per
## tick, so that's a step or two) and only falls back to the window search when the walk ends far off
## the road (a respawn or a teleport).
func closest(p: Vector3, hint: int = -1) -> int:
	var q := Vector3(p.x, 0.0, p.z)
	var n := positions.size()
	if hint >= 0 and hint < n:
		var i := hint
		var d := positions[i].distance_squared_to(q)
		for _step in WALK_MAX:
			var fwd := positions[(i + 1) % n].distance_squared_to(q)
			var back := positions[(i - 1 + n) % n].distance_squared_to(q)
			if fwd < d and fwd <= back:
				i = (i + 1) % n
				d = fwd
			elif back < d:
				i = (i - 1 + n) % n
				d = back
			else:
				break
		if d <= WALK_TRUST * WALK_TRUST * def.road_width * def.road_width:
			return i
	var best := 0
	var best_d := INF
	if hint < 0:
		for i in n:
			var d := positions[i].distance_squared_to(q)
			if d < best_d:
				best_d = d
				best = i
		return best
	for o in range(-SEARCH_WINDOW, SEARCH_WINDOW + 1):
		var i := posmod(hint + o, n)
		var d := positions[i].distance_squared_to(q)
		if d < best_d:
			best_d = d
			best = i
	return best

## Heading (rotation.y) that faces down the track at s (forward is -Z at heading 0).
func heading_at(s: float) -> float:
	var d := dir_at(s)
	return atan2(-d.x, -d.z)

## Radius of curvature at sample i (large on straights).
func radius_at(i: int) -> float:
	var a := positions[posmod(i - 2, positions.size())]
	var b := positions[i]
	var c := positions[posmod(i + 2, positions.size())]
	var area := absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) * 0.5
	if area < 0.0001:
		return INF
	return a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (4.0 * area)
