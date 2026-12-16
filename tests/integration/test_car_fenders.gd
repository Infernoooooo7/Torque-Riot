extends TestCase
## 1.0.8: better car bodies. The road cars' bodies were narrower than their wheel track, so the tops of
## the tyres stuck out like a buggy's. The five supercars now have wheel-arch fenders: painted shells
## over each tyre with a dark liner underneath. The open-wheel Apex F and the boxy Let's Go stay as
## they are. Same node names, same triangle budget (test_cars), no extra draws (paint + trim surfaces).

const FENDERED := ["nordvind", "monarque", "fulmine", "vento_arte", "albion", "bulldog"]  ## 1.0.27: + the muscle coupe
const WHEEL_R := 0.25
const WHEELS := [["WheelFL", -0.6, -0.72], ["WheelFR", 0.6, -0.72], ["WheelRL", -0.62, 0.74], ["WheelRR", 0.62, 0.74]]
const TYRE_HALF_W := 0.1  ## the part of the tread that must be covered from above

## Paint triangles of the body (world = model space), as [a, b, c] triples.
func _paint_tris(root: Node) -> Array:
	var out: Array = []
	var body := root.find_child("Body", true, false) as MeshInstance3D
	for s in body.mesh.get_surface_count():
		if KartVisual.surface_kind(body.mesh.surface_get_name(s)) != "paint":
			continue
		var arr := body.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var n := idx.size() if not idx.is_empty() else v.size()
		for i in range(0, n, 3):
			if idx.is_empty():
				out.append([v[i], v[i + 1], v[i + 2]])
			else:
				out.append([v[idx[i]], v[idx[i + 1]], v[idx[i + 2]]])
	return out

## Height of the paint right above (x, z) within [lo, hi], or -1: is the tyre top covered there?
func _paint_above(tris: Array, x: float, z: float, lo: float, hi: float) -> float:
	var p := Vector2(x, z)
	for t: Array in tris:
		var a := Vector2(t[0].x, t[0].z)
		var b := Vector2(t[1].x, t[1].z)
		var c := Vector2(t[2].x, t[2].z)
		var d := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
		if absf(d) < 1e-9:
			continue
		var w0 := ((b.y - c.y) * (p.x - c.x) + (c.x - b.x) * (p.y - c.y)) / d
		var w1 := ((c.y - a.y) * (p.x - c.x) + (a.x - c.x) * (p.y - c.y)) / d
		var w2 := 1.0 - w0 - w1
		if w0 < 0.0 or w1 < 0.0 or w2 < 0.0:
			continue
		var y: float = w0 * t[0].y + w1 * t[1].y + w2 * t[2].y
		if y >= lo and y <= hi:
			return y
	return -1.0

func test_supercars_have_wheel_arches_over_every_tyre() -> void:
	var cars := Prefs.GARAGE.CARS
	for i in cars.count():
		if not FENDERED.has(cars.ids[i]):
			continue
		var root: Node = (load(cars.models[i]) as PackedScene).instantiate()
		var tris := _paint_tris(root)
		for w: Array in WHEELS:
			var wx: float = w[1]
			var wz: float = w[2]
			for dx in [-TYRE_HALF_W, 0.0, TYRE_HALF_W]:  # across the tread, right over the axle
				var y := _paint_above(tris, wx + dx, wz, WHEEL_R * 2.0, WHEEL_R * 2.0 + 0.15)
				assert_gt(y, 0.0, "%s: painted arch over %s at x %+.2f" % [cars.ids[i], w[0], dx])
		var liner := false
		var body := root.find_child("Body", true, false) as MeshInstance3D
		for s in body.mesh.get_surface_count():
			liner = liner or KartVisual.surface_kind(body.mesh.surface_get_name(s)) == "trim"
		assert_true(liner, cars.ids[i] + ": dark arch liner")
		root.free()
