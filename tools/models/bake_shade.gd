extends RefCounted
## Ambient occlusion worked into a car's vertex colours (graphics brief, effect 5), for build_cars.gd and
## build_models.gd: how much light from all round each spot gets past the rest of the car. Long faces are cut
## where that changes, worst first and within the triangle budget, so a seat's shade doesn't smear across the floor.

const FINE := 320  ## directions, spread evenly; the same for every spot, so smooth panels stay smooth
const ROUGH := 90  ## for finding out where a cut is worth it
const LIFT := 0.003  ## m off the surface
const DARKEST := 0.38  ## the light left where none gets in
const UNDER_CAR := 0.3  ## light coming back up from the ground under the car (1 = from open ground)
const ROUNDS := 5
const WORTH := 0.045  ## a cut must change the shade by this much
const SHORTEST := 0.06  ## m, no edge is cut below this
const PLAIN: PackedStringArray = ["glass", "headlight", "taillight"]
## The glTF import shows vertex colours on every surface of a mesh but its first: let that be one that KartVisual
## dresses itself.
const FIRST: PackedStringArray = ["paint", "rubber"]

var _solid := TriangleMesh.new()
var _foot := Rect2()  ## the ground the car stands over
var _grounded := false
var _known: Array[Dictionary] = [{}, {}]
var _dirs: Array[PackedVector3Array] = [_spread(ROUGH), _spread(FINE)]

## Every mesh of the car but the hull plates (they come off). `budget`: triangles for the whole car.
static func work_in(root: Node3D, budget: int) -> void:
	var body: Array[MeshInstance3D] = []
	var all := PackedVector3Array()
	var have := 0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var faces := mi.mesh.get_faces()
		have += faces.size() / 3
		if mi.name.begins_with("HullPlate"):
			continue
		all.append_array(mi.transform * faces)
		if mi.name.begins_with("Wheel"):
			var own: RefCounted = new()  # it turns: only what turns with it counts
			own._solid.create_from_faces(faces)
			own._shade([mi] as Array[MeshInstance3D], 0, false)
		else:
			body.append(mi)
	var one: RefCounted = new()
	one._solid.create_from_faces(all)
	one._grounded = true
	var box := AABB(all[0], Vector3.ZERO)
	for p in all:
		box = box.expand(p)
	one._foot = Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	one._shade(body, budget - have, true)

static func _spread(n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n:
		var y := 1.0 - 2.0 * (i + 0.5) / n
		var a := PI * (3.0 - sqrt(5.0)) * i
		out.append(Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y)))
	return out

## Share of the light that reaches `p` on a surface facing `n`.
func light(p: Vector3, n: Vector3, fine: int = 1) -> float:
	var key := [Vector3i((p * 2000.0).round()), Vector3i((n * 20.0).round())]
	if _known[fine].has(key):
		return _known[fine][key]
	var from := p + n * LIFT
	var got := 0.0
	var all := 0.0
	for d in _dirs[fine]:
		var w := n.dot(d)
		if w < 0.02:
			continue
		all += w
		if not _solid.intersect_ray(from, d).is_empty():
			continue
		if _grounded and d.y < -0.001:
			var at := from - d * (from.y / d.y)
			got += w * (UNDER_CAR if _foot.has_point(Vector2(at.x, at.z)) else 1.0)
		else:
			got += w
	_known[fine][key] = lerpf(DARKEST, 1.0, got / maxf(all, 0.001))
	return _known[fine][key]

func _shade(meshes: Array[MeshInstance3D], spare: int, cut: bool) -> void:
	var soups: Array = []  # [mesh, surface, corners]: a corner is [place, normal, uv, tangent]
	for mi in meshes:
		for s in mi.mesh.get_surface_count():
			soups.append([mi, s, _soup(mi, s)])
	soups.sort_custom(func(a: Array, b: Array) -> bool: return _rank(a) < _rank(b))
	for k in ROUNDS if cut else 0:
		var left := _cut(soups, spare)
		if left == spare:
			break
		spare = left
	for mi in meshes:
		var out := ArrayMesh.new()
		for e: Array in soups:
			if e[0] != mi:
				continue
			var name: String = mi.mesh.surface_get_name(e[1])
			var plain := name.rstrip("0123456789") in PLAIN
			var back := mi.transform.affine_inverse() if _grounded else Transform3D()
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for c: Array in e[2]:
				if not plain:
					var l := light(c[0], c[1])
					st.set_color(Color(l, l, l))
				st.set_normal((back.basis * (c[1] as Vector3)).normalized())
				st.set_uv(c[2])
				st.set_tangent(Plane((back.basis * (c[3] as Plane).normal).normalized(), (c[3] as Plane).d))
				st.add_vertex(back * (c[0] as Vector3))
			st.index()
			st.commit(out)
			out.surface_set_name(out.get_surface_count() - 1, name)
			out.surface_set_material(out.get_surface_count() - 1, mi.mesh.surface_get_material(e[1]))
		mi.mesh = out

static func _rank(e: Array) -> int:
	return e[1] + (0 if (e[0] as MeshInstance3D).mesh.surface_get_name(e[1]).rstrip("0123456789") in FIRST else 100)

func _soup(mi: MeshInstance3D, s: int) -> Array:
	var arr := mi.mesh.surface_get_arrays(s)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: Variant = arr[Mesh.ARRAY_TEX_UV]
	var t: Variant = arr[Mesh.ARRAY_TANGENT]
	var idx: Variant = arr[Mesh.ARRAY_INDEX]
	var out: Array = []
	var xf := mi.transform if _grounded else Transform3D()
	for k in (idx as PackedInt32Array).size() if idx != null else v.size():
		var i: int = idx[k] if idx != null else k
		out.append([xf * v[i], (xf.basis * n[i]).normalized(), uv[i] if uv != null else Vector2.ZERO,
			Plane(xf.basis * Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2]), t[i * 4 + 3]) if t != null else Plane(1, 0, 0, 1)])
	return out

static func _edge(a: Array, b: Array) -> Array:
	var p := Vector3i(((a[0] as Vector3) * 5000.0).round())
	var q := Vector3i(((b[0] as Vector3) * 5000.0).round())
	return [p, q] if p < q else [q, p]

static func _middle(a: Array, b: Array) -> Array:
	var ta: Plane = a[3]
	var tb: Plane = b[3]
	return [((a[0] as Vector3) + (b[0] as Vector3)) * 0.5, ((a[1] as Vector3) + (b[1] as Vector3)).normalized(),
		((a[2] as Vector2) + (b[2] as Vector2)) * 0.5, Plane((ta.normal + tb.normal).normalized(), ta.d)]

## One round of cuts through the middles of edges whose shade isn't a straight line. Every triangle on an edge is cut
## with it, so no cracks open. Returns the triangles left to spend.
func _cut(soups: Array, spare: int) -> int:
	var worth := {}  # edge -> [how much it is off, triangles on it]
	for e: Array in soups:
		var c: Array = e[2]
		var plain: bool = (e[0] as MeshInstance3D).mesh.surface_get_name(e[1]).rstrip("0123456789") in PLAIN
		for i in range(0, c.size(), 3):
			for j in 3:
				var a: Array = c[i + j]
				var b: Array = c[i + (j + 1) % 3]
				var len := (a[0] as Vector3).distance_to(b[0])
				if len < SHORTEST * 2.0:
					continue
				var key := _edge(a, b)
				var m := _middle(a, b)
				var off := 0.0 if plain else absf(light(m[0], m[1], 0) - (light(a[0], a[1], 0) + light(b[0], b[1], 0)) * 0.5)
				var had: Array = worth.get(key, [0.0, 0])
				worth[key] = [maxf(had[0], off * len if off > WORTH else 0.0), had[1] + 1]
	var order := worth.keys().filter(func(k: Array) -> bool: return worth[k][0] > 0.0)
	order.sort_custom(func(a: Array, b: Array) -> bool: return worth[a][0] > worth[b][0])
	var cuts := {}
	for k: Array in order:
		if worth[k][1] <= spare:
			cuts[k] = true
			spare -= worth[k][1]
	if cuts.is_empty():
		return spare
	for e: Array in soups:
		var out: Array = []
		var c: Array = e[2]
		for i in range(0, c.size(), 3):
			var t := [c[i], c[i + 1], c[i + 2]]
			var m: Array = []
			for j in 3:
				m.append(_middle(t[j], t[(j + 1) % 3]) if cuts.has(_edge(t[j], t[(j + 1) % 3])) else null)
			var n := m.filter(func(x: Variant) -> bool: return x != null).size()
			if n == 0:
				out.append_array(t)
			elif n == 3:
				out.append_array([t[0], m[0], m[2], m[0], t[1], m[1], m[2], m[1], t[2], m[0], m[1], m[2]])
			else:
				while m[0] == null or (n == 2 and m[1] == null):  # turn it so that the first edge is cut (and the second)
					t = [t[1], t[2], t[0]]
					m = [m[1], m[2], m[0]]
				if n == 1:
					out.append_array([t[0], m[0], t[2], m[0], t[1], t[2]])
				else:
					out.append_array([m[0], t[1], m[1], t[0], m[0], m[1], t[0], m[1], t[2]])
		e[2] = out
	return spare
