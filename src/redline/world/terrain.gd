class_name RedlineTerrain
extends RefCounted
## Ground round a REDLINE circuit: a height grid from the world's own shape, cut and filled so the road
## always lies on it (or bridges over it, or runs through it), drawn as smooth-shaded chunks.

const CHUNK_CELLS := 24
const REACH := 84.0  ## m from the road the cutting and filling may reach
const BED := 0.9  ## m the ground lies under the road surface

var cell: float
var nx: int
var nz: int
var origin: Vector2
var h := PackedFloat32Array()
var _lo := PackedFloat32Array()  ## limits set by the road at every grid point
var _hi := PackedFloat32Array()

## `shape`: Callable(x, z) -> height without a road.
func _init(p_origin: Vector2, size: Vector2, p_cell: float, shape: Callable) -> void:
	origin = p_origin
	cell = p_cell
	nx = int(ceil(size.x / cell)) + 1
	nz = int(ceil(size.y / cell)) + 1
	h.resize(nx * nz)
	_lo.resize(nx * nz)
	_hi.resize(nx * nz)
	_lo.fill(-INF)
	_hi.fill(INF)
	for z in nz:
		for x in nx:
			h[z * nx + x] = shape.call(origin.x + x * cell, origin.y + z * cell)

## Fit the ground to the road. `rule` = Callable(sample) -> {"up": max slope of a cutting, "down": max
## slope of a bank, "clear": m the ground must stay below the road instead of touching it (bridges),
## "open": side (-1/1) that falls away under a gallery, "roof": m the hill must stand over the other side}.
func fit(path: TrackPath, wall: Callable, rule: Callable, every: int = 3) -> void:
	for i in range(0, path.count(), every):
		var r: Dictionary = rule.call(i)
		var up: float = r.get("up", 0.9)
		var down: float = r.get("down", 0.7)
		var clear: float = r.get("clear", 0.0)
		var open: float = r.get("open", 0.0)
		var roof: float = r.get("roof", 0.0)
		var shelf: float = maxf(cell * 1.35, r.get("shelf", 0.0))  # m of low ground beyond the barrier: no triangle may reach over the road
		var view: float = r.get("view", 0.0)  # side whose ground never rises above the road: the sea shows
		var p := path.positions[i]
		var rt := path.right_at(i)
		var tilt := -tan(deg_to_rad(path.bank_at(i)))
		var edge: float = wall.call(i)
		var x0 := maxi(0, int((p.x - REACH - origin.x) / cell))
		var x1 := mini(nx - 1, int((p.x + REACH - origin.x) / cell) + 1)
		var z0 := maxi(0, int((p.z - REACH - origin.y) / cell))
		var z1 := mini(nz - 1, int((p.z + REACH - origin.y) / cell) + 1)
		var fx := path.dirs[i].x
		var fz := path.dirs[i].z
		var slab := path.length / path.count() * every * 0.5 + cell * 0.8
		for z in range(z0, z1 + 1):
			var dz := origin.y + z * cell - p.z
			for x in range(x0, x1 + 1):
				var dx := origin.x + x * cell - p.x
				if absf(dx * fx + dz * fz) > slab:
					continue  # another sample is nearer
				var lat := dx * rt.x + dz * rt.z
				var d := maxf(0.0, absf(lat) - edge - shelf)
				var k := z * nx + x
				var base := p.y + clampf(lat, -edge, edge) * tilt - BED
				if clear > 0.0:
					if d < 14.0:
						_hi[k] = minf(_hi[k], base - clear + d * up)
					continue
				if roof > 0.0 and signf(lat) == -open and d > 0.0:
					_lo[k] = maxf(_lo[k], base + roof + d * 0.55)
					continue
				_hi[k] = minf(_hi[k], base + (0.0 if signf(lat) == view and view != 0.0 else d * up))
				if roof > 0.0 and signf(lat) == open:
					_lo[k] = maxf(_lo[k], base - d * 2.5)
				else:
					_lo[k] = maxf(_lo[k], base - d * (down * 2.2 if signf(lat) == view and view != 0.0 else down))
	for k in h.size():
		h[k] = minf(maxf(h[k], _lo[k]), _hi[k])

func at(x: float, z: float) -> float:
	var fx := clampf((x - origin.x) / cell, 0.0, nx - 1.001)
	var fz := clampf((z - origin.y) / cell, 0.0, nz - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var k := iz * nx + ix
	fx -= ix
	fz -= iz
	return lerpf(lerpf(h[k], h[k + 1], fx), lerpf(h[k + nx], h[k + nx + 1], fx), fz)

func normal(x: float, z: float) -> Vector3:
	return Vector3(at(x - cell, z) - at(x + cell, z), 2.0 * cell, at(x, z - cell) - at(x, z + cell)).normalized()

## Has the road pressed this ground into shape? (Nothing big should stand there.)
func worked(x: float, z: float) -> bool:
	var ix := clampi(roundi((x - origin.x) / cell), 0, nx - 1)
	var iz := clampi(roundi((z - origin.y) / cell), 0, nz - 1)
	return absf(h[iz * nx + ix] - _lo[iz * nx + ix]) < 0.01 or absf(h[iz * nx + ix] - _hi[iz * nx + ix]) < 0.01

## `skip_below`: cells entirely under this height are left out (sea floor).
func build(world: RedlineWorld, mat: Material, skip_below: float, far: float) -> void:
	var norms := PackedVector3Array()
	norms.resize(nx * nz)
	for z in nz:
		for x in nx:
			var a := h[z * nx + maxi(0, x - 1)] - h[z * nx + mini(nx - 1, x + 1)]
			var b := h[maxi(0, z - 1) * nx + x] - h[mini(nz - 1, z + 1) * nx + x]
			norms[z * nx + x] = Vector3(a, cell * 2.0, b).normalized()
	for cz in range(0, nz - 1, CHUNK_CELLS):
		for cx in range(0, nx - 1, CHUNK_CELLS):
			var w := mini(CHUNK_CELLS, nx - 1 - cx) + 1
			var d := mini(CHUNK_CELLS, nz - 1 - cz) + 1
			var v := PackedVector3Array()
			var n := PackedVector3Array()
			var idx := PackedInt32Array()
			for z in d:
				for x in w:
					var k := (cz + z) * nx + cx + x
					v.append(Vector3(origin.x + (cx + x) * cell, h[k], origin.y + (cz + z) * cell))
					n.append(norms[k])
			for z in d - 1:
				for x in w - 1:
					var a := z * w + x
					var top := maxf(maxf(v[a].y, v[a + 1].y), maxf(v[a + w].y, v[a + w + 1].y))
					if top < skip_below:
						continue
					if (x + z) % 2 == 0:
						idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
					else:
						idx.append_array([a, a + 1, a + w + 1, a, a + w + 1, a + w])
			if idx.is_empty():
				continue
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = v
			arr[Mesh.ARRAY_NORMAL] = n
			arr[Mesh.ARRAY_INDEX] = idx
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			world.add_mesh(m, mat, "Ground_%d_%d" % [cx, cz], far)

const MIST_STEP := 3  ## grid cells from one corner of the mist to the next
const MIST_REACH := 90.0  ## m: low is what lies under the land this far around
const ROAD_CLEAR := 30.0  ## m from the road's middle: the mist stays well under it
const UNDER_ROAD := Vector2(4.0, 11.0)  ## m below: none .. all of it

## A sheet of mist over the low ground (Mist): vertex alpha 0 where the land stops being low. Null: nothing is.
func low_mist(path: TrackPath, water: Callable, deep: float) -> ArrayMesh:
	var w := (nx - 1) / MIST_STEP + 1
	var d := (nz - 1) / MIST_STEP + 1
	var step := cell * MIST_STEP
	var low := PackedFloat32Array()
	low.resize(w * d)
	for z in d:
		for x in w:
			low[z * w + x] = maxf(h[mini(z * MIST_STEP, nz - 1) * nx + mini(x * MIST_STEP, nx - 1)], water.call(origin.x + x * step, origin.y + z * step))
	var around := low.duplicate()
	var reach := maxi(1, roundi(MIST_REACH / step * 0.5))
	for turn in 2:
		around = _smooth(_smooth(around, w, d, 1, 0, reach), w, d, 0, 1, reach)
	var road := PackedFloat32Array()  # lowest road near each corner
	road.resize(w * d)
	road.fill(INF)
	var far := int(ceil(ROAD_CLEAR / step)) + 1
	for i in range(0, path.count(), 4):
		var p := path.positions[i]
		var cx := roundi((p.x - origin.x) / step)
		var cz := roundi((p.z - origin.y) / step)
		for z in range(maxi(0, cz - far), mini(d, cz + far + 1)):
			for x in range(maxi(0, cx - far), mini(w, cx + far + 1)):
				road[z * w + x] = minf(road[z * w + x], p.y)
	var v := PackedVector3Array()
	var c := PackedColorArray()
	for z in d:
		for x in w:
			var k := z * w + x
			var under := around[k] - low[k]
			var y := low[k] + 1.5 + maxf(0.0, under) * 0.4
			var a := smoothstep(1.5, deep, under) * smoothstep(UNDER_ROAD.x, UNDER_ROAD.y, road[k] - y)
			if x == 0 or z == 0 or x == w - 1 or z == d - 1:
				a = 0.0
			v.append(Vector3(origin.x + x * step, y, origin.y + z * step))
			c.append(Color(1, 1, 1, a))
	var used := {}
	var idx := PackedInt32Array()
	for z in d - 1:
		for x in w - 1:
			var a := z * w + x
			if maxf(maxf(c[a].a, c[a + 1].a), maxf(c[a + w].a, c[a + w + 1].a)) < 0.03:
				continue
			for k: int in [a, a + 1, a + w, a + 1, a + w + 1, a + w]:
				if not used.has(k):
					used[k] = used.size()
				idx.append(used[k])
	if idx.is_empty():
		return null
	var pv := PackedVector3Array()
	var pc := PackedColorArray()
	var pn := PackedVector3Array()
	for k: int in used:  # in the order they were first used
		pv.append(v[k])
		pc.append(c[k])
		pn.append(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pv
	arr[Mesh.ARRAY_NORMAL] = pn
	arr[Mesh.ARRAY_COLOR] = pc
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Running mean over `reach` cells to either side, along x or z.
static func _smooth(a: PackedFloat32Array, w: int, d: int, dx: int, dz: int, reach: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(a.size())
	var n := w if dx == 1 else d
	var jump := 1 if dx == 1 else w
	for line in (d if dx == 1 else w):
		var from := line * (w if dx == 1 else 1)
		var sum := a[from] * (reach + 1)
		for k in range(1, reach + 1):
			sum += a[from + mini(k, n - 1) * jump]
		for k in n:
			out[from + k * jump] = sum / (reach * 2 + 1)
			sum += a[from + mini(k + reach + 1, n - 1) * jump] - a[from + maxi(k - reach, 0) * jump]
	return out
