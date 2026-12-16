extends SceneTree
## Builds the 0.8 car roster (owner request) as kart-sized, low-poly models: assets/models/cars/*.glb.
## Our own designs "in the style of" real car classes (no licensed models were reachable, see
## DECISIONS.md), fictional names, no badges or logos. Same wheel layout, node names and surface
## names as the scrap kart (paint / plate / headlight / taillight, HullPlateL/R, WheelFL..RR), so
## KartVisual can paint, light and damage every car the same way; the hitbox is the kart's ball.
## Run: godot --headless --path . --script res://tools/models/build_cars.gd

const OUT := "res://assets/models/cars/"
const BM := preload("res://tools/models/build_models.gd")

const WHEEL_R := 0.25  ## a bit smaller than the kart's 0.28: tucked into the arches
const WHEELS := [["WheelFL", -0.6, -0.72], ["WheelFR", 0.6, -0.72], ["WheelRL", -0.62, 0.74], ["WheelRR", 0.62, 0.74]]
const PLATE_X := 0.64  ## armour panels sit on the body sides
const LOFT_SUB := 3  ## 0.14.2: rings interpolated between each pair of loft sections (smooth silhouettes)
const LOFT_RING := 28
const WHEEL_SEGS := 36  ## around the tyre
## Tyre cross-section, inner bead -> over the tread -> outer bead: (radius / R, x / width, texture v).
## v matches tools/models/build_car_textures.gd (tread 0.36..0.64, grooves at 0.44 / 0.56).
const TYRE_PROFILE := [
	Vector3(0.70, -0.40, 0.0), Vector3(0.84, -0.49, 0.15), Vector3(0.94, -0.47, 0.27),
	Vector3(0.985, -0.42, 0.33), Vector3(1.0, -0.36, 0.36), Vector3(1.0, -0.12, 0.44), Vector3(1.0, 0.0, 0.5),
	Vector3(1.0, 0.12, 0.56), Vector3(1.0, 0.36, 0.64), Vector3(0.985, 0.42, 0.67), Vector3(0.94, 0.47, 0.73),
	Vector3(0.84, 0.49, 0.85), Vector3(0.70, 0.40, 1.0)]
## Alloy rim (outer face at +x): flange under the bead, lip, then the barrel seen from the hub side.
const RIM_PROFILE := [
	Vector3(0.69, 0.38, 0.0), Vector3(0.74, 0.46, 0.0), Vector3(0.72, 0.49, 0.0), Vector3(0.66, 0.48, 0.0),
	Vector3(0.63, 0.44, 0.0), Vector3(0.62, 0.2, 0.0), Vector3(0.62, -0.38, 0.0)]
const DISC_R := 0.56  ## brake disc radius / R (inside the barrel, behind the spokes)
const DISC_X := 0.12  ## disc face, x / width
const SPOKE_HUB_X := 0.32  ## concave alloy: the hub sits deeper than the lip
const SPOKE_LIP_X := 0.45

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var cars := [_nordvind(), _monarque(), _fulmine(), _apex(), _vento(), _albion(), _letsgo(), _bulldog()]
	for root: Node3D in cars:
		var path := OUT + root.name.to_snake_case() + ".glb"
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_scene(root, state)
		if err == OK:
			err = doc.write_to_filesystem(state, path)
		print("CAR %s -> %s (%s)" % [root.name, path, error_string(err)])
		root.free()
	quit()

# ------------------------------------------------------------------ helpers

## Side-profile prism: `profile` is a closed polygon of (z, y) points (front = -z). Width tapers
## linearly from `w_front` to `w_rear` along z and narrows towards the top by `tumble` (0..1).
func prism(mb: BM.MeshBuilder, key: String, profile: PackedVector2Array, w_front: float, w_rear: float,
		tumble: float = 0.15, x_center: float = 0.0) -> void:
	var zmin := INF
	var zmax := -INF
	var ymin := INF
	var ymax := -INF
	for p in profile:
		zmin = minf(zmin, p.x)
		zmax = maxf(zmax, p.x)
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
	var half := func(p: Vector2) -> float:
		var tz := (p.x - zmin) / maxf(zmax - zmin, 0.001)
		var ty := (p.y - ymin) / maxf(ymax - ymin, 0.001)
		return lerpf(w_front, w_rear, tz) * 0.5 * (1.0 - tumble * ty)
	var verts: Array[Vector3] = []
	var tris := Geometry2D.triangulate_polygon(profile)
	for side in [-1.0, 1.0]:  # flat side caps
		for i in range(0, tris.size(), 3):
			for j in 3:
				var p: Vector2 = profile[tris[i + j]]
				verts.append(Vector3(x_center + side * float(half.call(p)), p.y, p.x))
	var n := profile.size()
	for i in n:  # the skin around the profile
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[(i + 1) % n]
		var al := Vector3(x_center - float(half.call(a)), a.y, a.x)
		var ar := Vector3(x_center + float(half.call(a)), a.y, a.x)
		var bl := Vector3(x_center - float(half.call(b)), b.y, b.x)
		var br := Vector3(x_center + float(half.call(b)), b.y, b.x)
		verts.append_array([al, bl, br, al, br, ar])
	# Orient every triangle outwards from the prism's centre (profiles may be drawn either way).
	var centre := Vector3(x_center, (ymin + ymax) * 0.5, (zmin + zmax) * 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, verts.size(), 3):
		var v0 := verts[i]
		var v1 := verts[i + 1]
		var v2 := verts[i + 2]
		var nrm := (v1 - v0).cross(v2 - v0)
		if nrm.dot((v0 + v1 + v2) / 3.0 - centre) > 0.0:  # Godot front faces wind clockwise
			var t := v1
			v1 = v2
			v2 = t
		for v in [v0, v1, v2]:
			st.set_uv(Vector2(v.z + v.x, v.y))  # simple projection: enough for tangents/detail maps
			st.add_vertex(v)
	st.generate_normals()
	mb.add(key, st.commit(), Transform3D())


## Smooth lofted body (0.11 car rework): a run of rounded cross-sections from nose to tail, skinned
## with shared vertices so the surface shades smooth (curved fenders, rounded roofs). Each section:
## {z, w: half width, yb: bottom, yt: top, tw: top width ratio, n: squareness (2 = oval, 6 = boxy),
## x: centre}. Ends are capped flat.
func loft(mb: BM.MeshBuilder, key: String, sections: Array, ring_n: int = LOFT_RING) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for sec: Dictionary in _subdivide(sections):
		var ring: Array[Vector3] = []
		for k in ring_n:
			var a := TAU * float(k) / ring_n
			var c := cos(a)
			var sn := sin(a)
			var n: float = sec.get("n", 4.0)
			var ex := signf(c) * pow(absf(c), 2.0 / n)
			var ey := signf(sn) * pow(absf(sn), 2.0 / n)
			var ty := (ey + 1.0) * 0.5
			var y := lerpf(float(sec["yb"]), float(sec["yt"]), ty)
			var half := float(sec["w"]) * lerpf(1.0, float(sec.get("tw", 0.8)), ty)
			ring.append(Vector3(float(sec.get("x", 0.0)) + ex * half, y, float(sec["z"])))
		rings.append(ring)
	var idx := 0
	for r in rings.size():
		var ring: Array = rings[r]
		for k in ring_n:
			var v: Vector3 = ring[k]
			st.set_uv(Vector2(float(k) / ring_n, v.z))
			st.add_vertex(v)
	for r in rings.size() - 1:
		for k in ring_n:
			var a := r * ring_n + k
			var b := r * ring_n + (k + 1) % ring_n
			var c2 := (r + 1) * ring_n + k
			var d := (r + 1) * ring_n + (k + 1) % ring_n
			st.add_index(a)
			st.add_index(c2)
			st.add_index(b)
			st.add_index(b)
			st.add_index(c2)
			st.add_index(d)
	st.generate_normals()
	var body := st.commit()
	_fix_winding_outward(body)
	mb.add(key, body, Transform3D())
	for end in [0, rings.size() - 1]:  # flat end caps
		var cap := SurfaceTool.new()
		cap.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ring: Array = rings[end]
		var centre := Vector3.ZERO
		for v: Vector3 in ring:
			centre += v
		centre /= ring.size()
		for k in ring_n:
			var p0: Vector3 = ring[k]
			var p1: Vector3 = ring[(k + 1) % ring_n]
			for v in ([centre, p1, p0] if end == 0 else [centre, p0, p1]):
				cap.set_uv(Vector2(v.x, v.y))
				cap.add_vertex(v)
		cap.generate_normals()
		mb.add(key, cap.commit(), Transform3D())

## 0.14.2: Catmull-Rom between the hand-placed sections, so bodies curve smoothly from nose to tail
## instead of creasing at every section. z stays inside its span (no overshoot past the bumpers).
func _subdivide(sections: Array) -> Array:
	var keys := {"z": 0.0, "w": 0.5, "yb": 0.2, "yt": 0.4, "tw": 0.8, "n": 4.0, "x": 0.0}
	var out: Array = []
	var last := sections.size() - 1
	for i in last:
		var p0: Dictionary = sections[maxi(i - 1, 0)]
		var p1: Dictionary = sections[i]
		var p2: Dictionary = sections[i + 1]
		var p3: Dictionary = sections[mini(i + 2, last)]
		for step in LOFT_SUB:
			var t := float(step) / LOFT_SUB
			var sec := {}
			for k: String in keys:
				var d: float = keys[k]
				var a := float(p0.get(k, d))
				var b := float(p1.get(k, d))
				var c := float(p2.get(k, d))
				var e := float(p3.get(k, d))
				sec[k] = 0.5 * ((2.0 * b) + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - e) * t * t
					+ (3.0 * b - a - 3.0 * c + e) * t * t * t)
			sec["z"] = clampf(float(sec["z"]), minf(float(p1["z"]), float(p2["z"])), maxf(float(p1["z"]), float(p2["z"])))
			out.append(sec)
	out.append(sections[last])
	return out

## Surface of revolution about the X axis (wheels). `profile` points are (r, x, v); normals point to
## the left of the walk in the (r, x) plane (walking +x along a cylinder faces away from the axle).
## UV: u = around (0..1, seam duplicated), v from the profile, or planar over `planar_r` (discs).
func lathe(profile: Array, segs: int, planar_r: float = 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := profile.size()
	for j in n:
		var p: Vector3 = profile[j]
		var prev: Vector3 = profile[maxi(j - 1, 0)]
		var next: Vector3 = profile[mini(j + 1, n - 1)]
		var dr := next.x - prev.x
		var dx := next.y - prev.y
		var n2 := Vector2(dx, -dr).normalized()  # (r, x) components
		for k in segs + 1:
			var a := TAU * float(k) / segs
			var c := cos(a)
			var sn := sin(a)
			st.set_normal(Vector3(n2.y, n2.x * c, n2.x * sn).normalized())
			if planar_r > 0.0:
				st.set_uv(Vector2(0.5 + p.x * c / (2.0 * planar_r), 0.5 + p.x * sn / (2.0 * planar_r)))
			else:
				st.set_uv(Vector2(float(k) / segs, p.z))
			st.add_vertex(Vector3(p.y, p.x * c, p.x * sn))
	var row := segs + 1
	for j in n - 1:
		for k in segs:
			var i0 := j * row + k
			var i1 := i0 + 1
			var i2 := i0 + row
			var i3 := i2 + 1
			for tri in [[i0, i2, i1], [i1, i2, i3]]:
				st.add_index(tri[0])
				st.add_index(tri[1])
				st.add_index(tri[2])
	var m := st.commit()
	_orient_to_normals(m)
	return m

## Godot front faces wind clockwise: make every triangle face the way its vertex normals point.
func _orient_to_normals(m: ArrayMesh) -> void:
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ind: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in range(0, ind.size(), 3):
		var face := (v[ind[i + 1]] - v[ind[i]]).cross(v[ind[i + 2]] - v[ind[i]])
		if face.dot(nr[ind[i]] + nr[ind[i + 1]] + nr[ind[i + 2]]) > 0.0:
			var t := ind[i + 1]
			ind[i + 1] = ind[i + 2]
			ind[i + 2] = t
	arr[Mesh.ARRAY_INDEX] = ind
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

## Flip the loft's triangles if they face inwards (ring direction depends on the section maths).
func _fix_winding_outward(m: ArrayMesh) -> void:
	var arr := m.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ind: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var centre := Vector3.ZERO
	for v in verts:
		centre += v
	centre /= maxf(1.0, verts.size())
	var out_score := 0.0
	for i in range(0, ind.size(), 3):
		var v0 := verts[ind[i]]
		var nrm := (verts[ind[i + 1]] - v0).cross(verts[ind[i + 2]] - v0)
		out_score += nrm.dot(v0 - centre)
	if out_score > 0.0:  # Godot front faces wind clockwise: outward-facing cross products mean inward faces
		for i in range(0, ind.size(), 3):
			var t := ind[i + 1]
			ind[i + 1] = ind[i + 2]
			ind[i + 2] = t
		var nrm_arr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in nrm_arr.size():
			nrm_arr[i] = -nrm_arr[i]
		arr[Mesh.ARRAY_INDEX] = ind
		arr[Mesh.ARRAY_NORMAL] = nrm_arr
		m.clear_surfaces()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

func base(name: String, body: Color, extra: Dictionary = {}) -> Array:
	var root := Node3D.new()
	root.name = name
	var mb := BM.MeshBuilder.new()
	mb.material("paint", BM.mat(body, 0.55, 0.3))
	mb.material("carbon", BM.mat(Color(0.06, 0.06, 0.07), 0.5, 0.45))
	mb.material("glass", BM.mat(Color(0.08, 0.11, 0.16), 0.85, 0.06))
	mb.material("chrome", BM.mat(Color(0.75, 0.75, 0.78), 1.0, 0.15))
	mb.material("caliper", BM.mat(Color(0.8, 0.08, 0.05), 0.3, 0.4))
	mb.material("trim", BM.mat(Color(0.02, 0.02, 0.025), 0.3, 0.1))  # gloss-black lamp housings
	mb.material("interior", BM.mat(Color(0.045, 0.04, 0.04), 0.0, 0.75))  # leather / alcantara
	mb.material("headlight", BM.mat(Color(1, 0.97, 0.9), 0.0, 0.2, Color(1.0, 0.95, 0.85), 4.0))
	mb.material("taillight", BM.mat(Color(0.6, 0.05, 0.02), 0.0, 0.3, Color(1.0, 0.1, 0.05), 2.0))
	for k: String in extra:
		mb.material(k, extra[k])
	return [root, mb]

## Rim look per car: spokes (double = paired), colour, metallic, roughness.
const RIM_DEFAULT := {"spokes": 5, "double": true, "color": Color(0.62, 0.63, 0.66), "metal": 1.0, "rough": 0.22}

func finish(root: Node3D, mb: BM.MeshBuilder, plate_y: float = 0.36, plate_len: float = 1.3,
		wheel_r: float = WHEEL_R, wheel_w: float = 0.24, rim: Dictionary = {}, arches: bool = true) -> Node3D:
	if arches:
		fenders(mb, wheel_r, wheel_w)
	for spec: Array in WHEELS:  # calipers grip the disc behind the axle; they stay put while the wheel spins
		var out := signf(float(spec[1]))
		var ca := deg_to_rad(40.0)
		var cr := wheel_r * DISC_R * 0.84
		mb.box("caliper", Vector3(0.045, wheel_r * 0.2, wheel_r * 0.5),
			Vector3(float(spec[1]) + out * wheel_w * DISC_X, wheel_r + cr * cos(ca), float(spec[2]) + cr * sin(ca)),
			Vector3(-40.0, 0, 0))
	root.add_child(mb.build("Body", false))  # keep the smooth loft normals
	for side in [-1, 1]:  # side skirts double as the detachable armour plates
		var pb := BM.MeshBuilder.new()
		pb.material("plate", BM.mat(Color(0.5, 0.46, 0.4), 0.5, 0.45))
		pb.box("plate", Vector3(0.05, 0.16, plate_len), Vector3.ZERO)
		var plate := pb.build("HullPlate%s" % ("L" if side < 0 else "R"))
		plate.position = Vector3(PLATE_X * side, plate_y, 0.0)
		root.add_child(plate)
	var look := RIM_DEFAULT.merged(rim, true)
	for spec: Array in WHEELS:
		var w := _wheel(spec[0], float(spec[1]) > 0.0, wheel_r, wheel_w, look)
		w.position = Vector3(spec[1], wheel_r, spec[2])
		root.add_child(w)
	return root

## 1.0.8: wheel-arch fenders. The bodies are narrower than the wheel track, so each tyre gets a
## painted shell arching over its top (front to back, 150°), a painted outer lip and a dark liner
## underneath; the inner edge sinks into the body. Paint + trim surfaces: no extra draws.
const ARCH_SEGS := 12
const ARCH_SPAN_DEG := 68.0  ## each side of straight up
const ARCH_GAP := 0.018  ## m between tyre and liner
const ARCH_THICK := 0.03
const ARCH_IN := 0.85  ## inner edge, share of the tyre width inboard of its centre (sinks into the body)
const ARCH_OUT := 0.62  ## outer lip, share of the tyre width outboard

func fenders(mb: BM.MeshBuilder, R: float, W: float) -> void:
	for spec: Array in WHEELS:
		var cx: float = spec[1]
		var cz: float = spec[2]
		var side := signf(cx)
		var x_in := cx - side * W * ARCH_IN
		var x_out := cx + side * W * ARCH_OUT
		var r_in := R + ARCH_GAP
		var r_out := r_in + ARCH_THICK
		var top := SurfaceTool.new()  # outer shell + lip: paint
		top.begin(Mesh.PRIMITIVE_TRIANGLES)
		var liner := SurfaceTool.new()  # underside: dark
		liner.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in ARCH_SEGS:
			var a0 := deg_to_rad(-ARCH_SPAN_DEG + 2.0 * ARCH_SPAN_DEG * k / ARCH_SEGS)
			var a1 := deg_to_rad(-ARCH_SPAN_DEG + 2.0 * ARCH_SPAN_DEG * (k + 1) / ARCH_SEGS)
			var d0 := Vector3(0, cos(a0), sin(a0))
			var d1 := Vector3(0, cos(a1), sin(a1))
			var c := Vector3(0, R, cz)
			var quads := [  # [surface tool, 4 corners, normal hint (per corner)]
				[top, [Vector3(x_in, 0, 0) + c + d0 * r_out, Vector3(x_out, 0, 0) + c + d0 * r_out,
					Vector3(x_out, 0, 0) + c + d1 * r_out, Vector3(x_in, 0, 0) + c + d1 * r_out], [d0, d0, d1, d1]],
				[top, [Vector3(x_out, 0, 0) + c + d0 * r_in, Vector3(x_out, 0, 0) + c + d0 * r_out,
					Vector3(x_out, 0, 0) + c + d1 * r_out, Vector3(x_out, 0, 0) + c + d1 * r_in],
					[Vector3(side, 0, 0), Vector3(side, 0, 0), Vector3(side, 0, 0), Vector3(side, 0, 0)]],
				[liner, [Vector3(x_in, 0, 0) + c + d0 * r_in, Vector3(x_out, 0, 0) + c + d0 * r_in,
					Vector3(x_out, 0, 0) + c + d1 * r_in, Vector3(x_in, 0, 0) + c + d1 * r_in], [-d0, -d0, -d1, -d1]],
			]
			for q: Array in quads:
				var st: SurfaceTool = q[0]
				var v: Array = q[1]
				var nr: Array = q[2]
				for idx in [0, 1, 2, 0, 2, 3]:
					st.set_normal(nr[idx])
					st.set_uv(Vector2(float(k) / ARCH_SEGS, float(idx % 2)))
					st.add_vertex(v[idx])
		for pair in [[top, "paint"], [liner, "trim"]]:
			# Indexed like everything else in the surface: append_from() into an indexed surface drops
			# the vertices of an unindexed mesh (no index refers to them).
			(pair[0] as SurfaceTool).index()
			var m := (pair[0] as SurfaceTool).commit()
			_orient_to_normals(m)
			mb.add(pair[1], m, Transform3D())

## 0.14.2 wheel: lathed tyre (tread UVs), concave multi-spoke alloy with lip and barrel, hub, lug nuts,
## textured brake disc. Built for the right side; left wheels are the same turned 180° about Y.
func _wheel(wname: String, right: bool, R: float, W: float, look: Dictionary) -> MeshInstance3D:
	var wb := BM.MeshBuilder.new()
	wb.material("rubber", BM.mat(Color(0.035, 0.035, 0.04), 0.0, 0.85))
	wb.material("rim", BM.mat(look["color"], look["metal"], look["rough"]))
	wb.material("disc", BM.mat(Color(0.35, 0.35, 0.37), 0.9, 0.45))
	var flip := Transform3D() if right else Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var scaled := func(prof: Array) -> Array:
		var o: Array = []
		for p: Vector3 in prof:
			o.append(Vector3(p.x * R, p.y * W, p.z))
		return o
	wb.add("rubber", lathe(scaled.call(TYRE_PROFILE), WHEEL_SEGS), flip)
	wb.add("rim", lathe(scaled.call(RIM_PROFILE), WHEEL_SEGS), flip)
	var dr := DISC_R * R
	var dx := DISC_X * W
	var t := 0.012
	wb.add("disc", lathe([Vector3(dr, dx + t, 0), Vector3(R * 0.12, dx + t, 0)], WHEEL_SEGS, dr), flip)  # outer face
	wb.add("disc", lathe([Vector3(R * 0.2, dx - t, 0), Vector3(dr, dx - t, 0)], WHEEL_SEGS, dr), flip)  # inner face
	wb.add("disc", lathe([Vector3(dr, dx - t, 0), Vector3(dr, dx + t, 0)], WHEEL_SEGS, dr), flip)  # rim edge
	var n: int = look["spokes"]
	var r0 := R * 0.17
	var r1 := R * 0.64
	var x0 := SPOKE_HUB_X * W
	var x1 := SPOKE_LIP_X * W
	var tilt := atan2(x1 - x0, r1 - r0)
	var length := Vector2(r1 - r0, x1 - x0).length() * 1.04
	for k in n:
		for pair in ([-1.0, 1.0] if look["double"] else [0.0]):
			var a: float = TAU * k / n + float(pair) * deg_to_rad(5.5)
			var spoke := BoxMesh.new()
			spoke.size = Vector3(0.022, length, 0.03 if look["double"] else 0.045)
			var local := Transform3D(Basis(Vector3.BACK, -tilt), Vector3((x0 + x1) * 0.5, (r0 + r1) * 0.5, 0.0))
			wb.add("rim", spoke, flip * Transform3D(Basis(Vector3.RIGHT, a), Vector3.ZERO) * local)
	var hub := CylinderMesh.new()
	hub.top_radius = R * 0.2
	hub.bottom_radius = R * 0.22
	hub.height = 0.035
	hub.radial_segments = 16
	hub.rings = 1
	wb.add("rim", hub, flip * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(x0, 0, 0)))
	for k in 5:  # lug nuts
		var a := TAU * k / 5.0
		var nut := CylinderMesh.new()
		nut.top_radius = 0.009
		nut.bottom_radius = 0.011
		nut.height = 0.02
		nut.radial_segments = 6
		nut.rings = 1
		wb.add("rim", nut, flip * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(x0 + 0.02, cos(a) * R * 0.12, sin(a) * R * 0.12)))
	return wb.build(wname, false)

## 0.14.2 cockpit under the glass: trim floor, two bucket seats with headrests, dash, console, steering
## wheel. `y` = where the glass meets the body, `top` = glass height over the seats.
func cabin(mb: BM.MeshBuilder, z_front: float, z_rear: float, y: float, top: float, half_w: float = 0.3) -> void:
	var h := maxf(top - y, 0.12)
	var mid := (z_front + z_rear) * 0.5
	mb.box("interior", Vector3(half_w * 2.0, 0.02, z_rear - z_front), Vector3(0, y + 0.004, mid))
	var seat_z := lerpf(z_front, z_rear, 0.62)
	for s in [-1.0, 1.0]:
		var sx: float = s * half_w * 0.5
		mb.box("interior", Vector3(half_w * 0.62, h * 0.14, 0.16), Vector3(sx, y + h * 0.08, seat_z - 0.04))  # cushion
		mb.box("interior", Vector3(half_w * 0.62, h * 0.55, 0.05), Vector3(sx, y + h * 0.35, seat_z + 0.07), Vector3(-14, 0, 0))
		mb.box("interior", Vector3(half_w * 0.36, h * 0.16, 0.05), Vector3(sx, y + h * 0.7, seat_z + 0.1), Vector3(-10, 0, 0))
		for b in [-1.0, 1.0]:  # side bolsters
			mb.box("interior", Vector3(0.025, h * 0.3, 0.12), Vector3(sx + b * half_w * 0.3, y + h * 0.22, seat_z + 0.02))
	mb.box("interior", Vector3(half_w * 1.9, h * 0.22, 0.1), Vector3(0, y + h * 0.18, z_front + 0.07))  # dash
	mb.box("interior", Vector3(half_w * 0.3, h * 0.15, (seat_z - z_front) * 0.8), Vector3(0, y + h * 0.1, (z_front + seat_z) * 0.5))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.045
	ring.outer_radius = 0.058
	ring.rings = 20
	ring.ring_segments = 6
	mb.add("interior", ring, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(65.0)), Vector3(-half_w * 0.5, y + h * 0.32, z_front + 0.17)))

## 1.0.10: rear-deck louvres (an engine cover you see all race from the chase camera): carbon slats
## tilted back over a dark vent, following the deck from (z0, y0) to (z1, y1).
const LOUVRE_SLATS := 5
func louvres(mb: BM.MeshBuilder, z0: float, z1: float, y0: float, y1: float, half_w: float = 0.24) -> void:
	mb.box("trim", Vector3(half_w * 2.0, 0.006, z1 - z0 + 0.03), Vector3(0, (y0 + y1) * 0.5 + 0.002, (z0 + z1) * 0.5),
		Vector3(rad_to_deg(atan2(y0 - y1, z1 - z0)), 0, 0))
	for k in LOUVRE_SLATS:
		var t := (k + 0.5) / LOUVRE_SLATS
		mb.box("carbon", Vector3(half_w * 2.0, 0.016, 0.045), Vector3(0, lerpf(y0, y1, t) + 0.014, lerpf(z0, z1, t)), Vector3(-25, 0, 0))

## 1.0.10: vertical diffuser fins under the rear bumper.
const FIN_X: Array[float] = [-0.3, -0.12, 0.12, 0.3]
func diffuser_fins(mb: BM.MeshBuilder, z: float, y: float) -> void:
	for x in FIN_X:
		mb.box("carbon", Vector3(0.012, 0.09, 0.18), Vector3(x, y, z))

## 1.0.10: an exhaust tip with a dark bore (was a solid chrome rod).
func exhaust(mb: BM.MeshBuilder, pos: Vector3, r: float, length: float) -> void:
	mb.cyl("chrome", r, r, length, pos, Vector3(90, 0, 0), 10)
	mb.cyl("trim", r * 0.72, r * 0.72, 0.012, pos + Vector3(0, 0, length * 0.5 + 0.001), Vector3(90, 0, 0), 10)

## Door mirror (1.0): housing on a stalk back to the body, a mirror-glass face looking rearwards.
func mirror(mb: BM.MeshBuilder, key: String, pos: Vector3, side: float) -> void:
	mb.box(key, Vector3(0.12, 0.055, 0.075), pos)
	mb.box(key, Vector3(0.17, 0.02, 0.035), pos + Vector3(-side * 0.11, -0.025, -0.01), Vector3(0, 0, side * 10.0))
	mb.box("chrome", Vector3(0.1, 0.04, 0.004), pos + Vector3(0, 0, 0.039))

## Projector headlamp: gloss-black housing, chrome bowl, glowing lens.
func projector(mb: BM.MeshBuilder, pos: Vector3, r: float, face_deg: Vector3 = Vector3.ZERO) -> void:
	var b := Basis.from_euler(face_deg * PI / 180.0)
	var fwd := b * Vector3(0, 0, -1)
	var rot := face_deg + Vector3(90, 0, 0)
	mb.cyl("trim", r * 1.25, r * 1.25, 0.02, pos, rot, 12)
	mb.cyl("chrome", r * 1.05, r * 0.7, 0.025, pos + fwd * 0.012, rot, 12)
	mb.cyl("headlight", r * 0.55, r * 0.55, 0.02, pos + fwd * 0.024, rot, 10)

func lights(mb: BM.MeshBuilder, head_y: float, head_z: float, tail_y: float, tail_z: float, x: float = 0.36) -> void:
	for s in [-1.0, 1.0]:
		mb.box("trim", Vector3(0.24, 0.07, 0.04), Vector3(s * x, head_y, head_z + 0.006), Vector3(0, s * 12.0, 0))
		for k in 2:  # twin projectors
			projector(mb, Vector3(s * (x - 0.05 + k * 0.1), head_y + 0.005, head_z - 0.012 - k * 0.012), 0.022, Vector3(0, s * 12.0, 0))
		mb.box("headlight", Vector3(0.2, 0.008, 0.02), Vector3(s * x, head_y - 0.03, head_z - 0.02), Vector3(0, s * 12.0, 0))  # LED strip
		mb.box("taillight", Vector3(0.24, 0.05, 0.03), Vector3(s * x, tail_y, tail_z))
		mb.box("trim", Vector3(0.26, 0.065, 0.02), Vector3(s * x, tail_y, tail_z - 0.008))
	mb.box("taillight", Vector3(x * 2.0 - 0.24, 0.012, 0.02), Vector3(0, tail_y + 0.012, tail_z))  # full-width light bar

# ------------------------------------------------------------------ the roster

## Swedish-style hypercar: smooth low nose, bubble roof, roof-mounted rear wing on two struts.
func _nordvind() -> Node3D:
	var r: Array = base("Nordvind", Color(0.85, 0.85, 0.88))
	var mb: BM.MeshBuilder = r[1]
	loft(mb, "paint", [
		{"z": -1.18, "w": 0.5, "yb": 0.2, "yt": 0.3, "tw": 0.85, "n": 3.5},
		{"z": -0.95, "w": 0.62, "yb": 0.17, "yt": 0.4, "tw": 0.8, "n": 3.5},
		{"z": -0.6, "w": 0.66, "yb": 0.16, "yt": 0.48, "tw": 0.72, "n": 3.5},
		{"z": 0.0, "w": 0.62, "yb": 0.16, "yt": 0.5, "tw": 0.8, "n": 3.5},
		{"z": 0.6, "w": 0.68, "yb": 0.17, "yt": 0.54, "tw": 0.72, "n": 3.5},
		{"z": 1.05, "w": 0.65, "yb": 0.19, "yt": 0.5, "tw": 0.8, "n": 4.0},
		{"z": 1.17, "w": 0.6, "yb": 0.22, "yt": 0.46, "tw": 0.85, "n": 4.0}])
	loft(mb, "glass", [  # bubble roof
		{"z": -0.55, "w": 0.34, "yb": 0.46, "yt": 0.49, "tw": 0.9, "n": 2.6},
		{"z": -0.2, "w": 0.44, "yb": 0.47, "yt": 0.72, "tw": 0.65, "n": 2.6},
		{"z": 0.3, "w": 0.45, "yb": 0.5, "yt": 0.76, "tw": 0.62, "n": 2.6},
		{"z": 0.75, "w": 0.38, "yb": 0.52, "yt": 0.56, "tw": 0.85, "n": 2.6}])
	mb.box("carbon", Vector3(1.1, 0.035, 0.24), Vector3(0, 0.84, 1.0), Vector3(-6, 0, 0))  # wing
	for s in [-0.3, 0.3]:
		mb.box("carbon", Vector3(0.035, 0.3, 0.08), Vector3(s, 0.68, 1.0))
	mb.box("carbon", Vector3(1.05, 0.025, 0.16), Vector3(0, 0.18, -1.16))  # splitter
	for s in [-1.0, 1.0]:
		mb.box("carbon", Vector3(0.04, 0.16, 0.34), Vector3(s * 0.65, 0.4, 0.22), Vector3(0, s * 5.0, 0))  # side intakes
		mirror(mb, "carbon", Vector3(s * 0.69, 0.5, -0.36), s)
		exhaust(mb, Vector3(s * 0.22, 0.3, 1.19), 0.035, 0.08)
	lights(mb, 0.36, -1.08, 0.44, 1.17)
	mb.box("carbon", Vector3(0.9, 0.07, 0.2), Vector3(0, 0.22, 1.12))  # diffuser
	cabin(mb, -0.42, 0.5, 0.51, 0.74, 0.28)
	louvres(mb, 0.8, 1.0, 0.522, 0.504)
	diffuser_fins(mb, 1.12, 0.2)
	return finish(r[0], mb)

## French luxury hypercar: rounded, horseshoe grille, two-tone with a sweeping side curve, roof fin.
func _monarque() -> Node3D:
	var r: Array = base("Monarque", Color(0.1, 0.2, 0.45), {"accent": BM.mat(Color(0.05, 0.05, 0.06), 0.6, 0.3)})
	var mb: BM.MeshBuilder = r[1]
	loft(mb, "paint", [
		{"z": -1.15, "w": 0.52, "yb": 0.2, "yt": 0.36, "tw": 0.85, "n": 3.0},
		{"z": -0.9, "w": 0.63, "yb": 0.17, "yt": 0.47, "tw": 0.78, "n": 3.0},
		{"z": -0.55, "w": 0.66, "yb": 0.16, "yt": 0.54, "tw": 0.72, "n": 3.0},
		{"z": 0.1, "w": 0.64, "yb": 0.16, "yt": 0.56, "tw": 0.78, "n": 3.0},
		{"z": 0.7, "w": 0.68, "yb": 0.17, "yt": 0.57, "tw": 0.74, "n": 3.0},
		{"z": 1.1, "w": 0.64, "yb": 0.2, "yt": 0.5, "tw": 0.82, "n": 3.5},
		{"z": 1.16, "w": 0.6, "yb": 0.22, "yt": 0.47, "tw": 0.86, "n": 3.5}])
	loft(mb, "glass", [
		{"z": -0.5, "w": 0.36, "yb": 0.52, "yt": 0.55, "tw": 0.9, "n": 2.8},
		{"z": -0.15, "w": 0.45, "yb": 0.53, "yt": 0.77, "tw": 0.66, "n": 2.8},
		{"z": 0.3, "w": 0.46, "yb": 0.55, "yt": 0.8, "tw": 0.64, "n": 2.8},
		{"z": 0.75, "w": 0.4, "yb": 0.56, "yt": 0.6, "tw": 0.85, "n": 2.8}])
	for s in [-1.0, 1.0]:  # the dark sweeping side curve (two-tone)
		loft(mb, "accent", [
			{"z": -0.38, "w": 0.02, "yb": 0.24, "yt": 0.3, "tw": 1.0, "n": 4.0, "x": s * 0.67},
			{"z": -0.25, "w": 0.025, "yb": 0.24, "yt": 0.5, "tw": 1.0, "n": 4.0, "x": s * 0.67},
			{"z": 0.15, "w": 0.025, "yb": 0.26, "yt": 0.52, "tw": 1.0, "n": 4.0, "x": s * 0.665},
			{"z": 0.32, "w": 0.02, "yb": 0.26, "yt": 0.32, "tw": 1.0, "n": 4.0, "x": s * 0.66}], 8)
		for k in 4:  # quad-dot headlamps
			mb.box("headlight", Vector3(0.05, 0.05, 0.03), Vector3(s * (0.26 + k * 0.06), 0.42, -1.1 + k * 0.01))
		mirror(mb, "accent", Vector3(s * 0.7, 0.54, -0.34), s)
	mb.box("accent", Vector3(0.04, 0.1, 0.9), Vector3(0, 0.83, 0.32))  # roof fin
	mb.cyl("chrome", 0.15, 0.15, 0.04, Vector3(0, 0.34, -1.15), Vector3(90, 0, 0), 20)  # horseshoe grille
	mb.cyl("carbon", 0.11, 0.11, 0.05, Vector3(0, 0.33, -1.16), Vector3(90, 0, 0), 20)
	mb.box("taillight", Vector3(0.95, 0.035, 0.03), Vector3(0, 0.45, 1.16))  # light bar
	mb.box("carbon", Vector3(0.85, 0.07, 0.2), Vector3(0, 0.22, 1.1))
	for s in [-1.0, 1.0]:
		mb.box("trim", Vector3(0.28, 0.08, 0.03), Vector3(s * 0.35, 0.42, -1.085))  # lamp housing behind the dots
		mb.box("headlight", Vector3(0.24, 0.008, 0.02), Vector3(s * 0.35, 0.38, -1.1))  # LED brow
	cabin(mb, -0.38, 0.55, 0.565, 0.78, 0.3)
	louvres(mb, 0.8, 1.0, 0.553, 0.518)
	diffuser_fins(mb, 1.1, 0.2)
	return finish(r[0], mb, 0.36, 1.3, WHEEL_R, 0.24, {"spokes": 10, "double": false, "color": Color(0.78, 0.78, 0.8), "rough": 0.12})

## Italian wedge supercar: one sharp line from nose to roof, low wide haunches, hexagonal intakes,
## Y-shaped lamps. 0.11: lofted smooth body with a glass canopy, side intakes, splitter, diffuser.
func _fulmine() -> Node3D:
	var r: Array = base("Fulmine", Color(0.95, 0.75, 0.05))
	var mb: BM.MeshBuilder = r[1]
	loft(mb, "paint", [
		{"z": -1.22, "w": 0.5, "yb": 0.2, "yt": 0.27, "tw": 0.9, "n": 5.0},
		{"z": -1.0, "w": 0.6, "yb": 0.17, "yt": 0.36, "tw": 0.85, "n": 4.5},
		{"z": -0.62, "w": 0.66, "yb": 0.16, "yt": 0.47, "tw": 0.72, "n": 4.0},  # front arches
		{"z": -0.2, "w": 0.6, "yb": 0.16, "yt": 0.5, "tw": 0.8, "n": 4.0},  # waist
		{"z": 0.35, "w": 0.66, "yb": 0.16, "yt": 0.55, "tw": 0.72, "n": 4.0},
		{"z": 0.72, "w": 0.69, "yb": 0.17, "yt": 0.56, "tw": 0.7, "n": 4.0},  # rear haunches
		{"z": 1.1, "w": 0.64, "yb": 0.2, "yt": 0.5, "tw": 0.82, "n": 5.0},
		{"z": 1.18, "w": 0.6, "yb": 0.22, "yt": 0.46, "tw": 0.85, "n": 5.0}])
	loft(mb, "glass", [  # wedge canopy
		{"z": -0.5, "w": 0.34, "yb": 0.44, "yt": 0.47, "tw": 0.9, "n": 3.0},
		{"z": -0.15, "w": 0.42, "yb": 0.45, "yt": 0.66, "tw": 0.72, "n": 3.0},
		{"z": 0.2, "w": 0.43, "yb": 0.47, "yt": 0.72, "tw": 0.7, "n": 3.0},
		{"z": 0.55, "w": 0.4, "yb": 0.5, "yt": 0.62, "tw": 0.75, "n": 3.0},
		{"z": 0.75, "w": 0.32, "yb": 0.52, "yt": 0.54, "tw": 0.9, "n": 3.0}])
	loft(mb, "paint", [  # roof panel over the canopy
		{"z": -0.08, "w": 0.3, "yb": 0.68, "yt": 0.705, "tw": 0.95, "n": 4.0},
		{"z": 0.2, "w": 0.33, "yb": 0.715, "yt": 0.735, "tw": 0.95, "n": 4.0},
		{"z": 0.45, "w": 0.3, "yb": 0.65, "yt": 0.67, "tw": 0.95, "n": 4.0}])
	for s in [-1.0, 1.0]:
		mb.box("carbon", Vector3(0.05, 0.2, 0.38), Vector3(s * 0.66, 0.38, 0.32), Vector3(0, s * 6.0, s * 14.0))  # side intake
		mb.box("headlight", Vector3(0.26, 0.035, 0.05), Vector3(s * 0.38, 0.33, -1.08), Vector3(0, s * 18.0, -s * 22.0))
		mb.box("headlight", Vector3(0.12, 0.035, 0.05), Vector3(s * 0.46, 0.3, -1.04), Vector3(0, s * 18.0, s * 30.0))
		mb.box("taillight", Vector3(0.3, 0.035, 0.04), Vector3(s * 0.34, 0.44, 1.17), Vector3(0, 0, s * 12.0))
		mirror(mb, "carbon", Vector3(s * 0.7, 0.5, -0.32), s)
		exhaust(mb, Vector3(s * 0.1, 0.3, 1.2), 0.035, 0.08)  # exhaust tips
	mb.box("carbon", Vector3(1.05, 0.025, 0.14), Vector3(0, 0.18, -1.2))  # front splitter
	mb.box("carbon", Vector3(0.6, 0.06, 0.12), Vector3(0, 0.24, -1.17))  # lower grille
	mb.box("carbon", Vector3(0.95, 0.025, 0.16), Vector3(0, 0.58, 1.05))  # rear lip wing
	mb.box("carbon", Vector3(0.95, 0.08, 0.22), Vector3(0, 0.22, 1.1))  # diffuser
	for s in [-1.0, 1.0]:
		projector(mb, Vector3(s * 0.42, 0.33, -1.06), 0.022, Vector3(0, s * 18.0, 0))
	cabin(mb, -0.35, 0.45, 0.52, 0.67, 0.27)
	louvres(mb, 0.8, 1.0, 0.547, 0.516)
	diffuser_fins(mb, 1.1, 0.2)
	return finish(r[0], mb, 0.36, 1.3, WHEEL_R, 0.24, {"color": Color(0.12, 0.12, 0.13), "metal": 0.8, "rough": 0.3})

## Open-wheel formula racer: needle nose, sidepods, airbox, front and rear wings, halo.
func _apex() -> Node3D:
	var r: Array = base("ApexF", Color(0.75, 0.1, 0.1))
	var mb: BM.MeshBuilder = r[1]
	loft(mb, "paint", [  # needle nose + tub
		{"z": -1.26, "w": 0.06, "yb": 0.22, "yt": 0.27, "tw": 0.9, "n": 2.6},
		{"z": -0.9, "w": 0.1, "yb": 0.21, "yt": 0.33, "tw": 0.85, "n": 2.6},
		{"z": -0.4, "w": 0.2, "yb": 0.2, "yt": 0.42, "tw": 0.8, "n": 3.0},
		{"z": 0.2, "w": 0.25, "yb": 0.2, "yt": 0.44, "tw": 0.8, "n": 3.0},
		{"z": 0.9, "w": 0.2, "yb": 0.2, "yt": 0.36, "tw": 0.8, "n": 3.0},
		{"z": 1.0, "w": 0.16, "yb": 0.21, "yt": 0.3, "tw": 0.85, "n": 3.0}])
	prism(mb, "paint", PackedVector2Array([Vector2(-0.3, 0.2), Vector2(-0.25, 0.4), Vector2(0.45, 0.4),
		Vector2(0.7, 0.22)]), 0.9, 0.6, 0.1)  # sidepods
	prism(mb, "carbon", PackedVector2Array([Vector2(0.05, 0.44), Vector2(0.15, 0.72), Vector2(0.4, 0.72),
		Vector2(0.85, 0.4)]), 0.22, 0.14, 0.1)  # airbox / engine cover
	mb.box("carbon", Vector3(1.3, 0.03, 0.22), Vector3(0, 0.18, -1.22))  # front wing
	for s in [-1.0, 1.0]:
		mb.box("carbon", Vector3(0.03, 0.14, 0.26), Vector3(s * 0.64, 0.24, -1.22))  # endplates
		mb.box("carbon", Vector3(0.03, 0.4, 0.3), Vector3(s * 0.44, 0.58, 1.08))  # rear wing endplates
	mb.box("carbon", Vector3(0.88, 0.04, 0.26), Vector3(0, 0.76, 1.08))  # rear wing
	mb.box("carbon", Vector3(0.88, 0.03, 0.16), Vector3(0, 0.66, 1.05))
	mb.cyl("chrome", 0.03, 0.03, 0.5, Vector3(0, 0.62, -0.08), Vector3(0, 0, 90), 8)  # halo bar
	mb.cyl("chrome", 0.025, 0.025, 0.32, Vector3(0, 0.56, -0.26), Vector3(70, 0, 0), 8)
	mb.box("interior", Vector3(0.28, 0.05, 0.34), Vector3(0, 0.445, -0.1))  # cockpit opening
	mb.box("interior", Vector3(0.2, 0.1, 0.05), Vector3(0, 0.5, 0.06), Vector3(-15, 0, 0))  # headrest
	var ring := TorusMesh.new()
	ring.inner_radius = 0.045
	ring.outer_radius = 0.058
	ring.rings = 20
	ring.ring_segments = 6
	mb.add("interior", ring, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(70.0)), Vector3(0, 0.49, -0.22)))
	mb.box("glass", Vector3(0.22, 0.06, 0.012), Vector3(0, 0.5, -0.3), Vector3(-30, 0, 0))  # aeroscreen
	mb.box("taillight", Vector3(0.08, 0.06, 0.03), Vector3(0, 0.3, 1.0))  # rain light
	mb.box("headlight", Vector3(0.06, 0.03, 0.03), Vector3(0, 0.27, -1.26))
	return finish(r[0], mb, 0.3, 0.8, 0.29, 0.3, {"spokes": 8, "double": false, "color": Color(0.08, 0.08, 0.09), "metal": 0.6, "rough": 0.4}, false)

## Sculpted Italian hypercar: teardrop canopy, flowing haunches, quad exhausts in a circle.
func _vento() -> Node3D:
	var r: Array = base("VentoArte", Color(0.3, 0.32, 0.36))
	var mb: BM.MeshBuilder = r[1]
	loft(mb, "paint", [
		{"z": -1.16, "w": 0.48, "yb": 0.2, "yt": 0.3, "tw": 0.85, "n": 2.8},
		{"z": -0.9, "w": 0.64, "yb": 0.17, "yt": 0.42, "tw": 0.7, "n": 2.8},  # bulging front arches
		{"z": -0.55, "w": 0.6, "yb": 0.16, "yt": 0.48, "tw": 0.75, "n": 2.8},
		{"z": 0.0, "w": 0.57, "yb": 0.16, "yt": 0.5, "tw": 0.8, "n": 2.8},  # pinched waist
		{"z": 0.55, "w": 0.7, "yb": 0.17, "yt": 0.58, "tw": 0.62, "n": 2.8},  # flowing haunches
		{"z": 1.0, "w": 0.64, "yb": 0.2, "yt": 0.53, "tw": 0.75, "n": 3.0},
		{"z": 1.15, "w": 0.55, "yb": 0.24, "yt": 0.46, "tw": 0.85, "n": 3.0}])
	loft(mb, "glass", [  # teardrop canopy
		{"z": -0.6, "w": 0.3, "yb": 0.47, "yt": 0.5, "tw": 0.9, "n": 2.4},
		{"z": -0.2, "w": 0.4, "yb": 0.48, "yt": 0.74, "tw": 0.62, "n": 2.4},
		{"z": 0.25, "w": 0.38, "yb": 0.52, "yt": 0.79, "tw": 0.6, "n": 2.4},
		{"z": 0.6, "w": 0.26, "yb": 0.56, "yt": 0.64, "tw": 0.7, "n": 2.4},
		{"z": 0.75, "w": 0.16, "yb": 0.57, "yt": 0.6, "tw": 0.8, "n": 2.4}])
	mb.box("carbon", Vector3(0.3, 0.07, 0.48), Vector3(0, 0.62, 0.55))  # spine scoop
	for k in 4:  # quad exhaust cluster
		var a := TAU * (float(k) + 0.5) / 4.0
		exhaust(mb, Vector3(cos(a) * 0.07, 0.36 + sin(a) * 0.07, 1.16), 0.04, 0.08)
	mb.box("carbon", Vector3(0.7, 0.025, 0.14), Vector3(0, 0.54, 1.06), Vector3(-10, 0, 0))  # ducktail flap
	for s in [-1.0, 1.0]:
		projector(mb, Vector3(s * 0.34, 0.36, -1.09), 0.045)
		projector(mb, Vector3(s * 0.45, 0.35, -1.05), 0.034)
		mb.cyl("taillight", 0.05, 0.05, 0.03, Vector3(s * 0.38, 0.44, 1.14), Vector3(90, 0, 0), 12)
		mirror(mb, "carbon", Vector3(s * 0.62, 0.52, -0.38), s)
	mb.box("carbon", Vector3(1.0, 0.025, 0.14), Vector3(0, 0.18, -1.13))
	cabin(mb, -0.45, 0.4, 0.52, 0.75, 0.26)
	louvres(mb, 0.82, 0.98, 0.55, 0.532)
	diffuser_fins(mb, 1.1, 0.22)
	return finish(r[0], mb, 0.36, 1.3, WHEEL_R, 0.24, {"spokes": 6, "double": true})

## British supercar: teardrop glass canopy, deep side scoops, sharp lamp slashes, active wing.
func _albion() -> Node3D:
	var r: Array = base("Albion", Color(0.98, 0.45, 0.05))
	var mb: BM.MeshBuilder = r[1]
	loft(mb, "paint", [
		{"z": -1.16, "w": 0.5, "yb": 0.2, "yt": 0.29, "tw": 0.85, "n": 3.6},
		{"z": -0.9, "w": 0.62, "yb": 0.17, "yt": 0.4, "tw": 0.78, "n": 3.6},
		{"z": -0.5, "w": 0.65, "yb": 0.16, "yt": 0.5, "tw": 0.72, "n": 3.6},
		{"z": 0.15, "w": 0.6, "yb": 0.16, "yt": 0.52, "tw": 0.76, "n": 3.6},
		{"z": 0.75, "w": 0.67, "yb": 0.17, "yt": 0.54, "tw": 0.72, "n": 3.6},
		{"z": 1.1, "w": 0.62, "yb": 0.2, "yt": 0.48, "tw": 0.82, "n": 4.0},
		{"z": 1.16, "w": 0.58, "yb": 0.22, "yt": 0.45, "tw": 0.86, "n": 4.0}])
	loft(mb, "glass", [  # teardrop canopy, tapering to the tail
		{"z": -0.62, "w": 0.32, "yb": 0.47, "yt": 0.5, "tw": 0.9, "n": 2.6},
		{"z": -0.2, "w": 0.44, "yb": 0.48, "yt": 0.76, "tw": 0.64, "n": 2.6},
		{"z": 0.35, "w": 0.4, "yb": 0.51, "yt": 0.78, "tw": 0.6, "n": 2.6},
		{"z": 0.85, "w": 0.2, "yb": 0.5, "yt": 0.55, "tw": 0.8, "n": 2.6}])
	for s in [-1.0, 1.0]:
		mb.box("carbon", Vector3(0.06, 0.22, 0.44), Vector3(s * 0.63, 0.38, 0.15), Vector3(0, s * 8.0, 0))  # deep scoop
		mb.box("headlight", Vector3(0.26, 0.012, 0.04), Vector3(s * 0.36, 0.345, -1.1), Vector3(0, s * 15.0, s * 18.0))  # LED slash
		projector(mb, Vector3(s * 0.38, 0.32, -1.09), 0.022, Vector3(0, s * 15.0, 0))
		mb.box("taillight", Vector3(0.36, 0.03, 0.03), Vector3(s * 0.28, 0.46, 1.16), Vector3(0, 0, -s * 8.0))
		mirror(mb, "carbon", Vector3(s * 0.68, 0.5, -0.36), s)
	mb.box("carbon", Vector3(0.95, 0.03, 0.2), Vector3(0, 0.6, 1.06), Vector3(-14, 0, 0))  # active wing
	mb.box("carbon", Vector3(1.05, 0.025, 0.16), Vector3(0, 0.18, -1.15))
	mb.box("carbon", Vector3(0.85, 0.07, 0.2), Vector3(0, 0.22, 1.1))
	cabin(mb, -0.45, 0.5, 0.53, 0.76, 0.28)
	louvres(mb, 0.88, 1.02, 0.518, 0.494, 0.2)
	diffuser_fins(mb, 1.1, 0.2)
	return finish(r[0], mb, 0.36, 1.3, WHEEL_R, 0.24, {"spokes": 10, "double": false, "color": Color(0.16, 0.16, 0.17), "metal": 0.9, "rough": 0.25})

## Meme car: a cartoon boxy white convertible with big round "eye" headlamps and a grin grille.
func _letsgo() -> Node3D:
	var r: Array = base("LetsGo", Color(0.95, 0.95, 0.93), {"interior": BM.mat(Color(0.55, 0.12, 0.1), 0.0, 0.7)})
	var mb: BM.MeshBuilder = r[1]
	loft(mb, "paint", [  # a soft rounded box on wheels
		{"z": -1.13, "w": 0.56, "yb": 0.24, "yt": 0.58, "tw": 0.92, "n": 6.0},
		{"z": -1.05, "w": 0.63, "yb": 0.2, "yt": 0.62, "tw": 0.94, "n": 6.0},
		{"z": 1.05, "w": 0.63, "yb": 0.2, "yt": 0.62, "tw": 0.94, "n": 6.0},
		{"z": 1.13, "w": 0.56, "yb": 0.24, "yt": 0.58, "tw": 0.92, "n": 6.0}])
	cabin(mb, -0.5, 0.85, 0.62, 0.98, 0.45)  # open top: red seats
	mb.box("chrome", Vector3(1.16, 0.32, 0.03), Vector3(0, 0.8, -0.58), Vector3(-20, 0, 0))  # windscreen frame
	mb.box("glass", Vector3(1.1, 0.28, 0.02), Vector3(0, 0.8, -0.57), Vector3(-20, 0, 0))
	for s in [-1.0, 1.0]:  # big round cartoon eyes
		mb.cyl("headlight", 0.14, 0.14, 0.04, Vector3(s * 0.3, 0.46, -1.13), Vector3(90, 0, 0), 16)
		mb.cyl("carbon", 0.05, 0.05, 0.05, Vector3(s * 0.3, 0.48, -1.15), Vector3(90, 0, 0), 10)
		mb.box("taillight", Vector3(0.16, 0.12, 0.03), Vector3(s * 0.38, 0.45, 1.13))
	mb.box("chrome", Vector3(0.5, 0.05, 0.03), Vector3(0, 0.3, -1.14))  # grin
	mb.box("chrome", Vector3(0.08, 0.05, 0.03), Vector3(-0.27, 0.33, -1.14), Vector3(0, 0, 30))
	mb.box("chrome", Vector3(0.08, 0.05, 0.03), Vector3(0.27, 0.33, -1.14), Vector3(0, 0, -30))
	return finish(r[0], mb, 0.42, 1.6, WHEEL_R, 0.24, {"spokes": 6, "double": false, "color": Color(0.85, 0.85, 0.88), "rough": 0.08}, false)

const BULLDOG_GLASS_RING := 20  ## coarser rings on the greenhouse and roof: the 12k triangle budget
const BULLDOG_ROOF_RING := 16

## American-style muscle coupe (1.0.27): a long bonnet with a chrome supercharger blower poking through
## it, fastback roof, wide rear haunches, quad round lamps in a full-width grille, chrome bumpers, a
## ducktail and twin chrome pipes. Front-engined: the cabin sits well back. Our own design, no badges.
func _bulldog() -> Node3D:
	var r: Array = base("Bulldog", Color(0.08, 0.24, 0.14))
	var mb: BM.MeshBuilder = r[1]
	loft(mb, "paint", [  # squarer sections than the supercars: an upright nose and a cut-off tail
		{"z": -1.17, "w": 0.6, "yb": 0.21, "yt": 0.45, "tw": 0.94, "n": 6.0},
		{"z": -1.06, "w": 0.65, "yb": 0.18, "yt": 0.5, "tw": 0.9, "n": 5.5},
		{"z": -0.72, "w": 0.67, "yb": 0.17, "yt": 0.51, "tw": 0.86, "n": 5.0},  # front arches
		{"z": -0.25, "w": 0.65, "yb": 0.17, "yt": 0.52, "tw": 0.86, "n": 5.0},  # cowl
		{"z": 0.2, "w": 0.63, "yb": 0.17, "yt": 0.53, "tw": 0.86, "n": 5.0},  # coke-bottle waist
		{"z": 0.74, "w": 0.73, "yb": 0.18, "yt": 0.56, "tw": 0.76, "n": 4.5},  # wide rear haunches
		{"z": 1.08, "w": 0.67, "yb": 0.2, "yt": 0.55, "tw": 0.88, "n": 5.5},
		{"z": 1.17, "w": 0.61, "yb": 0.23, "yt": 0.51, "tw": 0.92, "n": 6.0}])
	loft(mb, "glass", [  # fastback greenhouse: raked screen, upright side glass, a long sloping rear glass
		{"z": -0.32, "w": 0.46, "yb": 0.5, "yt": 0.53, "tw": 0.9, "n": 4.5},
		{"z": -0.04, "w": 0.48, "yb": 0.5, "yt": 0.78, "tw": 0.8, "n": 4.5},
		{"z": 0.3, "w": 0.48, "yb": 0.51, "yt": 0.79, "tw": 0.78, "n": 4.5},
		{"z": 0.68, "w": 0.46, "yb": 0.53, "yt": 0.66, "tw": 0.82, "n": 4.5},
		{"z": 1.0, "w": 0.4, "yb": 0.54, "yt": 0.57, "tw": 0.9, "n": 4.5}], BULLDOG_GLASS_RING)
	loft(mb, "paint", [  # a solid roof over the side windows, its ends tucked into the glass
		{"z": -0.12, "w": 0.3, "yb": 0.735, "yt": 0.745, "tw": 0.9, "n": 5.0},
		{"z": -0.05, "w": 0.395, "yb": 0.72, "yt": 0.787, "tw": 0.88, "n": 5.0},
		{"z": 0.3, "w": 0.405, "yb": 0.73, "yt": 0.802, "tw": 0.88, "n": 5.0},
		{"z": 0.6, "w": 0.39, "yb": 0.645, "yt": 0.712, "tw": 0.88, "n": 5.0},
		{"z": 0.67, "w": 0.3, "yb": 0.645, "yt": 0.655, "tw": 0.9, "n": 5.0}], BULLDOG_ROOF_RING)
	# The blower: a dark cut-out in the bonnet, a twin-lobe chrome case with fins, the belt-driven
	# snout pulley at the front and an injector scoop on top (dark, so the hood view isn't a mirror).
	mb.box("trim", Vector3(0.32, 0.02, 0.42), Vector3(0, 0.512, -0.64))
	for s in [-1.0, 1.0]:
		mb.cyl("chrome", 0.058, 0.058, 0.36, Vector3(s * 0.055, 0.565, -0.64), Vector3(90, 0, 0), 10)  # rotor lobes
	mb.box("carbon", Vector3(0.22, 0.024, 0.36), Vector3(0, 0.618, -0.64))  # crinkle-black top plate
	for k in 4:  # cooling fins round the case
		mb.box("chrome", Vector3(0.25, 0.1, 0.012), Vector3(0, 0.565, -0.78 + k * 0.093))
	mb.cyl("trim", 0.05, 0.05, 0.03, Vector3(0, 0.56, -0.84), Vector3(90, 0, 0), 12)  # drive pulley
	mb.box("trim", Vector3(0.055, 0.06, 0.02), Vector3(0, 0.52, -0.84))  # belt down into the bay
	mb.box("carbon", Vector3(0.18, 0.08, 0.15), Vector3(0, 0.668, -0.6))  # injector scoop
	mb.box("chrome", Vector3(0.19, 0.09, 0.012), Vector3(0, 0.668, -0.672))  # its polished lip
	mb.box("trim", Vector3(0.15, 0.055, 0.012), Vector3(0, 0.672, -0.677))  # and open mouth
	# Front: full-width black grille with quad round lamps, chrome bumper bar, chin spoiler.
	mb.box("trim", Vector3(1.02, 0.17, 0.03), Vector3(0, 0.355, -1.17))
	for y in [0.445, 0.265]:
		mb.box("chrome", Vector3(1.06, 0.015, 0.035), Vector3(0, y, -1.172))  # grille surround
	mb.box("chrome", Vector3(0.3, 0.012, 0.01), Vector3(0, 0.355, -1.187))  # centre bar
	for s in [-1.0, 1.0]:
		for k in 2:
			var p := Vector3(s * (0.3 + k * 0.13), 0.36, -1.19)
			mb.cyl("chrome", 0.052, 0.052, 0.02, p, Vector3(90, 0, 0), 12)  # bezel
			mb.cyl("headlight", 0.04, 0.04, 0.02, p + Vector3(0, 0, -0.006), Vector3(90, 0, 0), 10)
	mb.box("chrome", Vector3(1.18, 0.05, 0.07), Vector3(0, 0.235, -1.19))  # bumper bar
	mb.box("carbon", Vector3(1.0, 0.025, 0.12), Vector3(0, 0.18, -1.15))  # chin spoiler
	# Rear: ducktail, a black tail panel with three-segment lamps each side, chrome bumper, twin pipes.
	mb.box("paint", Vector3(0.9, 0.025, 0.12), Vector3(0, 0.56, 1.12), Vector3(-10, 0, 0))
	mb.box("trim", Vector3(1.04, 0.12, 0.02), Vector3(0, 0.43, 1.175))
	for s in [-1.0, 1.0]:
		for k in 3:
			mb.box("taillight", Vector3(0.12, 0.07, 0.02), Vector3(s * (0.17 + k * 0.135), 0.43, 1.183))
		exhaust(mb, Vector3(s * 0.32, 0.23, 1.19), 0.042, 0.1)
		mirror(mb, "chrome", Vector3(s * 0.64, 0.56, -0.22), s)
		mb.box("trim", Vector3(0.05, 0.07, 0.26), Vector3(s * 0.645, 0.47, 0.33), Vector3(0, s * 4.0, 0))  # side scoop
	mb.box("chrome", Vector3(1.14, 0.05, 0.06), Vector3(0, 0.3, 1.19))  # bumper bar
	mb.box("carbon", Vector3(0.9, 0.08, 0.1), Vector3(0, 0.22, 1.14))  # valance
	cabin(mb, -0.22, 0.6, 0.53, 0.78, 0.29)
	return finish(r[0], mb, 0.36, 1.3, WHEEL_R, 0.24, {"spokes": 5, "double": false, "color": Color(0.85, 0.85, 0.88), "rough": 0.08})
