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

## parts: [Mesh, Transform3D, Color, glow, metal]; COLOR.a carries roughness.
static func build(parts: Array, mat: Material = null) -> ArrayMesh:
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var c := PackedColorArray()
	var u2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var cache := {}
	for p: Array in parts:
		if not cache.has(p[0]):
			cache[p[0]] = (p[0] as Mesh).surface_get_arrays(0)
		var a: Array = cache[p[0]]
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
