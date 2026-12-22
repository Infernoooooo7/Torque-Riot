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
## 3D circuits (REDLINE, 2.0): filled only when the def has `points3`; `is_3d` is false on kart tracks.
var is_3d: bool = false
var ups: PackedVector3Array = []  ## road surface normal per sample (slope + bank)
var widths: PackedFloat32Array = []  ## m
var banks: PackedFloat32Array = []  ## deg, + = the right-hand side is lower
var curvatures: PackedFloat32Array = []  ## 1/m seen from above, + = bends right

const HEIGHT_WEIGHT := 3.0  ## `closest` on 3D paths: a metre of height counts as this many on the flat
const SPLINE_SWEEPS := 40  ## relaxation sweeps of the periodic spline (error halves each sweep)
const DENSE_3D := 24  ## arc-length table entries per control segment
const CURVE_SMOOTH := 3  ## samples either side averaged into the curvature

func _init(p_def: TrackDef) -> void:
	def = p_def
	var d3 := p_def as RedlineTrackDef
	if d3 != null and not d3.points3.is_empty():
		_init_3d(d3)
		return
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

# ------------------------------------------------------------------ 3D circuits (REDLINE)

## Periodic C2 cubic spline through points3 (curvature without kinks: the car and the camera feel every
## one at 300 km/h), sampled evenly by arc length. Widths and banks ride on the same spline.
func _init_3d(d3: RedlineTrackDef) -> void:
	is_3d = true
	var pts := d3.points3
	var n := pts.size()
	var m := _bend(pts)
	var shape := PackedVector3Array()  # (width, bank, 0) per control point, on the same kind of spline
	for i in n:
		shape.append(Vector3(d3.widths[i] if d3.widths.size() == n else def.road_width, d3.banks[i] if d3.banks.size() == n else 0.0, 0.0))
	var shape_m := _bend(shape)
	var cum := PackedFloat32Array([0.0])
	var total := 0.0
	var last := pts[0]
	for i in n:
		for k in range(1, DENSE_3D + 1):
			var q := _spline(pts, m, i, float(k) / DENSE_3D)
			total += q.distance_to(last)
			cum.append(total)
			last = q
	length = total
	var samples := int(floor(length / def.sample_step))
	var j := 0
	for i in samples:
		var s := float(i) * length / samples
		while j < cum.size() - 2 and cum[j + 1] < s:
			j += 1
		var f := (float(j) + (s - cum[j]) / maxf(0.0001, cum[j + 1] - cum[j])) / DENSE_3D
		var seg := mini(int(f), n - 1)
		var t := f - seg
		positions.append(_spline(pts, m, seg, t))
		dirs.append(_spline_dir(pts, m, seg, t).normalized())
		dists.append(s)
		var wb := _spline(shape, shape_m, seg, t)
		widths.append(wb.x)
		banks.append(wb.y)
	var step := length / samples
	var raw := PackedFloat32Array()
	for i in samples:
		var a := dirs[(i - 1 + samples) % samples]
		var b := dirs[(i + 1) % samples]
		raw.append(wrapf(atan2(b.x, -b.z) - atan2(a.x, -a.z), -PI, PI) / (2.0 * step))
	for i in samples:
		var sum := 0.0
		for o in range(-CURVE_SMOOTH, CURVE_SMOOTH + 1):
			sum += raw[posmod(i + o, samples)]
		curvatures.append(sum / (CURVE_SMOOTH * 2 + 1))
	for i in samples:
		ups.append(across_at(i).cross(dirs[i]).normalized())

## Second derivatives of the periodic cubic spline through `pts` (relaxation: halves the error each sweep).
static func _bend(pts: PackedVector3Array) -> PackedVector3Array:
	var n := pts.size()
	var m := PackedVector3Array()
	m.resize(n)
	for _sweep in SPLINE_SWEEPS:
		for i in n:
			var rhs := 6.0 * (pts[(i - 1 + n) % n] - 2.0 * pts[i] + pts[(i + 1) % n])
			m[i] = (rhs - m[(i - 1 + n) % n] - m[(i + 1) % n]) * 0.25
	return m

static func _spline(p: PackedVector3Array, m: PackedVector3Array, i: int, t: float) -> Vector3:
	var j := (i + 1) % p.size()
	var u := 1.0 - t
	return p[i] * u + p[j] * t + (m[i] * (u * u * u - u) + m[j] * (t * t * t - t)) / 6.0

static func _spline_dir(p: PackedVector3Array, m: PackedVector3Array, i: int, t: float) -> Vector3:
	var j := (i + 1) % p.size()
	var u := 1.0 - t
	return p[j] - p[i] + (m[i] * (1.0 - 3.0 * u * u) + m[j] * (3.0 * t * t - 1.0)) / 6.0

func up_at(i: int) -> Vector3:
	return ups[posmod(i, ups.size())] if is_3d else Vector3.UP

func width_at(i: int) -> float:
	return widths[posmod(i, widths.size())] if is_3d else def.road_width

func bank_at(i: int) -> float:
	return banks[posmod(i, banks.size())] if is_3d else 0.0

## Unit vector to the right along the (banked) road surface; `right_at` stays level.
func across_at(i: int) -> Vector3:
	var r := right_at(i)
	if not is_3d:
		return r
	var b := deg_to_rad(bank_at(i))
	return r * cos(b) - r.cross(dirs[posmod(i, dirs.size())]) * sin(b)

## Point on the road surface `s` m from the line and `x` m right of the centre.
func surface_point(s: float, x: float) -> Vector3:
	var f := wrap_s(s) / length * positions.size()
	var i := int(floor(f)) % positions.size()
	return pos_at(s) + across_at(i).lerp(across_at(i + 1), f - floor(f)) * x

func _gap(i: int, p: Vector3) -> float:
	var d := positions[i] - p
	return d.x * d.x + d.z * d.z + d.y * d.y * HEIGHT_WEIGHT * HEIGHT_WEIGHT

## `closest` where roads cross over each other: height counts, so a car under a bridge stays on its road.
func _closest_3d(p: Vector3, hint: int) -> int:
	var n := positions.size()
	if hint >= 0 and hint < n:
		var i := hint
		var d := _gap(i, p)
		for _step in WALK_MAX:
			var fwd := _gap((i + 1) % n, p)
			var back := _gap((i - 1 + n) % n, p)
			if fwd < d and fwd <= back:
				i = (i + 1) % n
				d = fwd
			elif back < d:
				i = (i - 1 + n) % n
				d = back
			else:
				break
		var trust := WALK_TRUST * width_at(i)
		if d <= trust * trust:
			return i
	var best := 0
	var best_d := INF
	for k in (n if hint < 0 else SEARCH_WINDOW * 2 + 1):
		var i := k if hint < 0 else posmod(hint - SEARCH_WINDOW + k, n)
		var d := _gap(i, p)
		if d < best_d:
			best_d = d
			best = i
	return best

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
	if is_3d:
		return _closest_3d(p, hint)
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
	if is_3d:
		var k := absf(curvatures[posmod(i, curvatures.size())])
		return 1.0 / k if k > 0.0001 else INF
	var a := positions[posmod(i - 2, positions.size())]
	var b := positions[i]
	var c := positions[posmod(i + 2, positions.size())]
	var area := absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) * 0.5
	if area < 0.0001:
		return INF
	return a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (4.0 * area)
