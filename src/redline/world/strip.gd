class_name RedlineStrip
extends RefCounted
## Meshes swept along a REDLINE circuit: barriers, rails, tunnel tubes, bridge decks, verges. A profile
## is a list of [x, y, colour, glow]: x metres outward from the reference line, y up; consecutive
## points become a flat-shaded band. Colour alpha = how rough concrete-like the band is (0 = smooth
## metal). All bands of a chunk are one mesh with one material (redline/strip.gdshader).

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var uvs := PackedVector2Array()  ## metres along, metres round the profile
var uv2s := PackedVector2Array()  ## across the light map 0..1, glow
var cols := PackedColorArray()
var idx := PackedInt32Array()

func is_empty() -> bool:
	return verts.is_empty()

## Sweep `profile` from sample `from` to `to` (may run past the end of the lap), a ring every `every`.
## `base` = the line's distance from the centre at a sample; side -1 left, +1 right.
func sweep(path: TrackPath, from: int, to: int, every: int, side: float, base: Callable, profile: Array,
		follow_bank: bool = true) -> void:
	var n := path.count()
	var rings: Array[int] = []
	var i := from
	while i < to:
		rings.append(i)
		i += every
	rings.append(to)
	var bands := profile.size() - 1
	for b in bands:
		var p0: Array = profile[b]
		var p1: Array = profile[b + 1]
		if p0.is_empty() or p1.is_empty():
			continue  # a gap in the profile
		var d := Vector2(maxf(p1[0], -20.0) - maxf(p0[0], -20.0), p1[1] - p0[1])
		if d.length_squared() < 0.000001:
			continue
		var nn := Vector2(-d.y, d.x).normalized()
		var c0: Color = p0[2]
		var c1: Color = p1[2]
		var start := verts.size()
		for r in rings:
			var k := posmod(r, n)
			var across := path.across_at(k)
			var level := path.right_at(k)
			var up := path.up_at(k) if follow_bank else Vector3.UP
			var off: float = base.call(k)
			var foot := path.positions[k] + across * off * side
			var out := (across if follow_bank else level) * side
			var s := path.dists[k] + (path.length if r >= n else 0.0)
			var nrm := (out * nn.x + up * nn.y).normalized()
			var x0: float = maxf(p0[0], -off)  # -INF in a profile = the centreline
			var x1: float = maxf(p1[0], -off)
			verts.append(foot + out * x0 + up * p0[1])
			verts.append(foot + out * x1 + up * p1[1])
			norms.append(nrm)
			norms.append(nrm)
			uvs.append(Vector2(s, p0[1] - x0))
			uvs.append(Vector2(s, p1[1] - x1))
			uv2s.append(Vector2(0.5 + 0.5 * side * clampf(1.0 + minf(x0, 0.0) / off, 0.0, 1.0), p0[3]))
			uv2s.append(Vector2(0.5 + 0.5 * side * clampf(1.0 + minf(x1, 0.0) / off, 0.0, 1.0), p1[3]))
			cols.append(c0)
			cols.append(c1)
		for q in rings.size() - 1:
			var a := start + q * 2
			var t := [a, a + 2, a + 1, a + 1, a + 2, a + 3] if side > 0.0 else [a, a + 1, a + 2, a + 1, a + 3, a + 2]
			for e: int in t:
				idx.append(e)

func commit() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
