class_name RedlineKit
extends RefCounted
## Props for REDLINE worlds: many primitives baked into one mesh with one shared material
## (redline/prop.gdshader: vertex colour, UV2 = glow and metal), so a lamp post, a gantry or a house is
## a single draw, and a thousand of them still are.

static var _mat: ShaderMaterial

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://src/shaders/redline/prop.gdshader")
	return _mat

## A shape's arrays without asking the renderer for them back: that stalls, and off the main thread it fails.
static func arrays_of(shape: Variant) -> Array:
	if shape is Array:  # SurfaceTool.commit_to_arrays(), indexed
		return shape
	if shape is BoxMesh:
		return _box((shape as BoxMesh).size)
	if shape is CylinderMesh:
		return _tube(shape)
	if shape is SphereMesh:
		return _ball(shape)
	if shape is CapsuleMesh:
		return _capsule(shape)
	if shape is PrismMesh:
		return _prism(shape)
	return (shape as Mesh).surface_get_arrays(0)

static func _pack(v: PackedVector3Array, n: PackedVector3Array, ix: PackedInt32Array) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_INDEX] = ix
	return a

static func _box(size: Vector3) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var ix := PackedInt32Array()
	var h := size * 0.5
	for axis in 3:
		for way: float in [1.0, -1.0]:
			var out := Vector3.ZERO
			out[axis] = way
			var a := Vector3.ZERO
			a[(axis + 1) % 3] = 1.0
			var b := out.cross(a)
			var base := v.size()
			for q: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
				v.append((out + a * q.x + b * q.y) * h)
				n.append(out)
			ix.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	return _pack(v, n, ix)

## Turned on a lathe: each [radius, height, normal outwards, normal up] is a ring, from the top down.
## `flat` = the rings come in pairs that don't share a smooth edge with the next pair.
static func _lathe(rings: Array, seg: int, flat: bool = false) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var ix := PackedInt32Array()
	var turn := PackedVector2Array()
	for k in seg + 1:
		turn.append(Vector2(sin(TAU * k / seg), cos(TAU * k / seg)))
	for r: Array in rings:
		for t in turn:
			v.append(Vector3(t.x * r[0], r[1], t.y * r[0]))
			n.append(Vector3(t.x * r[2], r[3], t.y * r[2]))
	for r in range(0, rings.size() - 1, 2 if flat else 1):
		for k in seg:
			var a := r * (seg + 1) + k
			var b := a + seg + 1
			if rings[r][0] > 0.0:
				ix.append_array([a, a + 1, b + 1] if rings[r + 1][0] > 0.0 else [a, a + 1, b])
			if rings[r + 1][0] > 0.0:
				ix.append_array([a, b + 1, b])
	return _pack(v, n, ix)

static func _tube(m: CylinderMesh) -> Array:
	var h := m.height * 0.5
	var slope := Vector2(m.height, m.bottom_radius - m.top_radius).normalized()
	var rings: Array = [[m.top_radius, h, slope.x, slope.y], [m.bottom_radius, -h, slope.x, slope.y]]
	if m.cap_top and m.top_radius > 0.0:
		rings = [[0.0, h, 0.0, 1.0], [m.top_radius, h, 0.0, 1.0]] + rings
	if m.cap_bottom and m.bottom_radius > 0.0:
		rings += [[m.bottom_radius, -h, 0.0, -1.0], [0.0, -h, 0.0, -1.0]]
	return _lathe(rings, m.radial_segments, true)

static func _arc(rings: Array, r: float, high: float, lift: float, from: float, to: float, steps: int) -> void:
	for k in steps + 1:
		var a := lerpf(from, to, float(k) / steps)
		var out := Vector2(sin(a) / r, cos(a) / high).normalized()
		rings.append([maxf(0.0, sin(a) * r) if absf(sin(a)) > 1e-6 else 0.0, lift + cos(a) * high, out.x, out.y])

static func _ball(m: SphereMesh) -> Array:
	var rings: Array = []
	if m.is_hemisphere:
		_arc(rings, m.radius, m.height, 0.0, 0.0, PI * 0.5, m.rings)
		rings += [[m.radius, 0.0, 0.0, -1.0], [0.0, 0.0, 0.0, -1.0]]
	else:
		_arc(rings, m.radius, m.height * 0.5, 0.0, 0.0, PI, m.rings + 1)
	return _lathe(rings, m.radial_segments)

static func _capsule(m: CapsuleMesh) -> Array:
	var rings: Array = []
	var half := m.height * 0.5 - m.radius
	_arc(rings, m.radius, m.radius, half, 0.0, PI * 0.5, m.rings + 1)
	_arc(rings, m.radius, m.radius, -half, PI * 0.5, PI, m.rings + 1)
	return _lathe(rings, m.radial_segments)

static func _prism(m: PrismMesh) -> Array:
	var h := m.size * 0.5
	var top := lerpf(-h.x, h.x, m.left_to_right)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var ix := PackedInt32Array()
	var l := Vector3(-h.x, -h.y, h.z)
	var r := Vector3(h.x, -h.y, h.z)
	var t := Vector3(top, h.y, h.z)
	var back := Vector3(0, 0, -m.size.z)
	for f: Array in [[l, t, r], [r + back, t + back, l + back], [r, t, t + back, r + back], [l + back, t + back, t, l], [l + back, l, r, r + back]]:
		var out: Vector3 = ((f[0] as Vector3) - f[2]).cross((f[0] as Vector3) - f[1]).normalized()
		var base := v.size()
		for p: Vector3 in f:
			v.append(p)
			n.append(out)
		for k in range(1, f.size() - 1):
			ix.append_array([base, base + k, base + k + 1])
	return _pack(v, n, ix)

## parts: [Mesh or arrays, Transform3D, Color, glow, metal]; COLOR.a carries roughness.
static func build(parts: Array, mat: Material = null) -> ArrayMesh:
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var c := PackedColorArray()
	var u2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var cache := {}
	for p: Array in parts:
		var a: Array
		if p[0] is Array:
			a = p[0]
		else:
			if not cache.has(p[0]):
				cache[p[0]] = arrays_of(p[0])
			a = cache[p[0]]
		var xf: Transform3D = p[1]
		var nb := xf.basis.inverse().transposed()
		var base := v.size()
		var pv: PackedVector3Array = xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		v.append_array(pv)
		for q in a[Mesh.ARRAY_NORMAL] as PackedVector3Array:
			nn.append((nb * q).normalized())
		var gm := Vector2(p[3] if p.size() > 3 else 0.0, p[4] if p.size() > 4 else 0.0)
		for _k in pv.size():
			c.append(p[2])
			u2.append(gm)
		var flip := xf.basis.determinant() < 0.0
		var ii: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for k in range(0, ii.size(), 3):
			idx.append(base + ii[k])
			idx.append(base + ii[k + (2 if flip else 1)])
			idx.append(base + ii[k + (1 if flip else 2)])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV2] = u2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, mat if mat != null else material())
	return m

static func at(x: float, y: float, z: float, basis: Basis = Basis()) -> Transform3D:
	return Transform3D(basis, Vector3(x, y, z))

static func box(size: Vector3) -> BoxMesh:
	return ThemeKit.box(size)

static func tube(r0: float, r1: float, h: float, seg: int = 8) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = r0
	m.top_radius = r1
	m.height = h
	m.radial_segments = seg
	m.rings = 0
	return m

## A straight beam from a to b (cables, struts).
static func beam(a: Vector3, b: Vector3, w: float) -> Transform3D:
	var d := b - a
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
	var bs := Basis.looking_at(d, up)
	return Transform3D(bs * Basis.from_scale(Vector3(w, w, d.length())), (a + b) * 0.5)

static func rough(c: Color, r: float) -> Color:
	return Color(c.r, c.g, c.b, r)
