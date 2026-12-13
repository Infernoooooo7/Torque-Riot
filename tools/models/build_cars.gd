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

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var cars := [_nordvind(), _monarque(), _fulmine(), _apex(), _vento(), _albion(), _letsgo()]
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

func base(name: String, body: Color, extra: Dictionary = {}) -> Array:
	var root := Node3D.new()
	root.name = name
	var mb := BM.MeshBuilder.new()
	mb.material("paint", BM.mat(body, 0.55, 0.3))
	mb.material("carbon", BM.mat(Color(0.06, 0.06, 0.07), 0.5, 0.45))
	mb.material("glass", BM.mat(Color(0.03, 0.05, 0.08), 0.9, 0.08))
	mb.material("chrome", BM.mat(Color(0.75, 0.75, 0.78), 1.0, 0.15))
	mb.material("headlight", BM.mat(Color(1, 0.97, 0.9), 0.0, 0.2, Color(1.0, 0.95, 0.85), 4.0))
	mb.material("taillight", BM.mat(Color(0.6, 0.05, 0.02), 0.0, 0.3, Color(1.0, 0.1, 0.05), 2.0))
	for k: String in extra:
		mb.material(k, extra[k])
	return [root, mb]

func finish(root: Node3D, mb: BM.MeshBuilder, plate_y: float = 0.36, plate_len: float = 1.3,
		wheel_r: float = WHEEL_R, wheel_w: float = 0.24) -> Node3D:
	root.add_child(mb.build("Body"))
	for side in [-1, 1]:  # side skirts double as the detachable armour plates
		var pb := BM.MeshBuilder.new()
		pb.material("plate", BM.mat(Color(0.5, 0.46, 0.4), 0.5, 0.45))
		pb.box("plate", Vector3(0.05, 0.16, plate_len), Vector3.ZERO)
		var plate := pb.build("HullPlate%s" % ("L" if side < 0 else "R"))
		plate.position = Vector3(PLATE_X * side, plate_y, 0.0)
		root.add_child(plate)
	for spec: Array in WHEELS:
		var wb := BM.MeshBuilder.new()
		wb.material("rubber", BM.mat(Color(0.04, 0.04, 0.04), 0.0, 0.9))
		wb.material("rim", BM.mat(Color(0.55, 0.55, 0.58), 1.0, 0.25))
		wb.cyl("rubber", wheel_r, wheel_r, wheel_w, Vector3.ZERO, Vector3(0, 0, 90), 18)
		wb.cyl("rim", wheel_r * 0.62, wheel_r * 0.62, wheel_w + 0.02, Vector3.ZERO, Vector3(0, 0, 90), 10)
		var w := wb.build(spec[0])
		w.position = Vector3(spec[1], wheel_r, spec[2])
		root.add_child(w)
	return root

func lights(mb: BM.MeshBuilder, head_y: float, head_z: float, tail_y: float, tail_z: float, x: float = 0.36) -> void:
	for s in [-1.0, 1.0]:
		mb.box("headlight", Vector3(0.22, 0.05, 0.04), Vector3(s * x, head_y, head_z), Vector3(0, s * 12.0, 0))
		mb.box("taillight", Vector3(0.24, 0.05, 0.03), Vector3(s * x, tail_y, tail_z))

# ------------------------------------------------------------------ the roster

## Swedish-style hypercar: smooth low nose, bubble roof, roof-mounted rear wing on two struts.
func _nordvind() -> Node3D:
	var r: Array = base("Nordvind", Color(0.85, 0.85, 0.88))
	var mb: BM.MeshBuilder = r[1]
	prism(mb, "paint", PackedVector2Array([Vector2(-1.15, 0.2), Vector2(-1.18, 0.36), Vector2(-0.6, 0.48),
		Vector2(0.75, 0.52), Vector2(1.15, 0.5), Vector2(1.17, 0.22)]), 1.22, 1.3, 0.2)
	prism(mb, "glass", PackedVector2Array([Vector2(-0.55, 0.48), Vector2(-0.15, 0.74), Vector2(0.35, 0.76),
		Vector2(0.8, 0.52)]), 0.88, 0.8, 0.25)
	mb.box("carbon", Vector3(1.1, 0.04, 0.22), Vector3(0, 0.82, 1.0), Vector3(-6, 0, 0))  # wing
	for s in [-0.3, 0.3]:
		mb.box("carbon", Vector3(0.04, 0.28, 0.08), Vector3(s, 0.66, 1.0))
	mb.box("carbon", Vector3(1.0, 0.06, 0.3), Vector3(0, 0.22, -1.08))  # splitter
	for s in [-1.0, 1.0]:
		mb.box("carbon", Vector3(0.04, 0.16, 0.32), Vector3(s * 0.63, 0.4, 0.2))  # side intakes
	lights(mb, 0.4, -1.12, 0.45, 1.16)
	return finish(r[0], mb)

## French luxury hypercar: rounded, horseshoe grille, two-tone with a sweeping side curve, roof fin.
func _monarque() -> Node3D:
	var r: Array = base("Monarque", Color(0.1, 0.2, 0.45), {"accent": BM.mat(Color(0.05, 0.05, 0.06), 0.6, 0.3)})
	var mb: BM.MeshBuilder = r[1]
	prism(mb, "paint", PackedVector2Array([Vector2(-1.12, 0.2), Vector2(-1.16, 0.4), Vector2(-0.7, 0.54),
		Vector2(0.7, 0.56), Vector2(1.13, 0.48), Vector2(1.15, 0.22)]), 1.24, 1.3, 0.25)
	prism(mb, "glass", PackedVector2Array([Vector2(-0.5, 0.54), Vector2(-0.15, 0.78), Vector2(0.3, 0.8),
		Vector2(0.75, 0.56)]), 0.9, 0.84, 0.3)
	prism(mb, "accent", PackedVector2Array([Vector2(-0.35, 0.24), Vector2(-0.25, 0.5), Vector2(0.15, 0.52),
		Vector2(0.3, 0.26)]), 1.28, 1.32, 0.0)  # the side curve
	mb.box("accent", Vector3(0.05, 0.1, 0.9), Vector3(0, 0.82, 0.3))  # roof fin
	mb.cyl("chrome", 0.15, 0.15, 0.04, Vector3(0, 0.36, -1.15), Vector3(90, 0, 0), 14)  # horseshoe grille
	mb.cyl("carbon", 0.11, 0.11, 0.05, Vector3(0, 0.34, -1.16), Vector3(90, 0, 0), 14)
	for s in [-1.0, 1.0]:
		for k in 4:  # quad-dot headlamps
			mb.box("headlight", Vector3(0.05, 0.05, 0.03), Vector3(s * (0.28 + k * 0.06), 0.42, -1.1))
	mb.box("taillight", Vector3(0.9, 0.04, 0.03), Vector3(0, 0.46, 1.15))  # light bar
	return finish(r[0], mb)

## Italian wedge supercar: one sharp line from nose to roof, hexagonal intakes, Y-shaped lamps.
func _fulmine() -> Node3D:
	var r: Array = base("Fulmine", Color(0.95, 0.75, 0.05))
	var mb: BM.MeshBuilder = r[1]
	prism(mb, "paint", PackedVector2Array([Vector2(-1.2, 0.2), Vector2(-1.2, 0.3), Vector2(0.15, 0.72),
		Vector2(0.65, 0.66), Vector2(1.15, 0.5), Vector2(1.16, 0.22)]), 1.22, 1.3, 0.3)
	prism(mb, "glass", PackedVector2Array([Vector2(-0.45, 0.5), Vector2(0.12, 0.71), Vector2(0.5, 0.67),
		Vector2(0.55, 0.52)]), 0.96, 0.9, 0.3)
	for s in [-1.0, 1.0]:
		mb.box("carbon", Vector3(0.06, 0.2, 0.36), Vector3(s * 0.64, 0.38, 0.35), Vector3(0, 0, s * 18.0))
		mb.box("headlight", Vector3(0.24, 0.04, 0.04), Vector3(s * 0.36, 0.35, -1.12), Vector3(0, s * 20.0, -s * 25.0))
		mb.box("headlight", Vector3(0.12, 0.04, 0.04), Vector3(s * 0.42, 0.31, -1.1), Vector3(0, s * 20.0, s * 30.0))
		mb.box("taillight", Vector3(0.28, 0.04, 0.03), Vector3(s * 0.34, 0.46, 1.16), Vector3(0, 0, s * 15.0))
	mb.box("carbon", Vector3(0.9, 0.03, 0.16), Vector3(0, 0.6, 1.05))  # low wing
	mb.box("carbon", Vector3(0.9, 0.08, 0.2), Vector3(0, 0.24, 1.12))  # diffuser
	return finish(r[0], mb)

## Open-wheel formula racer: needle nose, sidepods, airbox, front and rear wings, halo.
func _apex() -> Node3D:
	var r: Array = base("ApexF", Color(0.75, 0.1, 0.1))
	var mb: BM.MeshBuilder = r[1]
	prism(mb, "paint", PackedVector2Array([Vector2(-1.25, 0.22), Vector2(-1.25, 0.28), Vector2(-0.4, 0.42),
		Vector2(0.2, 0.44), Vector2(0.9, 0.36), Vector2(1.0, 0.2)]), 0.18, 0.5, 0.1)  # tub + nose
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
	mb.box("glass", Vector3(0.3, 0.06, 0.34), Vector3(0, 0.45, -0.1))  # cockpit opening
	mb.box("taillight", Vector3(0.08, 0.06, 0.03), Vector3(0, 0.3, 1.0))  # rain light
	mb.box("headlight", Vector3(0.06, 0.03, 0.03), Vector3(0, 0.27, -1.26))
	return finish(r[0], mb, 0.3, 0.8, 0.29, 0.3)

## Sculpted Italian hypercar: teardrop canopy, flowing haunches, quad exhausts in a circle.
func _vento() -> Node3D:
	var r: Array = base("VentoArte", Color(0.3, 0.32, 0.36))
	var mb: BM.MeshBuilder = r[1]
	prism(mb, "paint", PackedVector2Array([Vector2(-1.14, 0.2), Vector2(-1.17, 0.36), Vector2(-0.75, 0.5),
		Vector2(0.55, 0.58), Vector2(1.05, 0.52), Vector2(1.14, 0.24)]), 1.2, 1.3, 0.3)
	prism(mb, "glass", PackedVector2Array([Vector2(-0.6, 0.5), Vector2(-0.2, 0.76), Vector2(0.25, 0.8),
		Vector2(0.62, 0.58)]), 0.82, 0.7, 0.35)
	mb.box("carbon", Vector3(0.36, 0.08, 0.5), Vector3(0, 0.62, 0.5))  # spine scoop
	for k in 4:  # quad exhaust cluster
		var a := TAU * (float(k) + 0.5) / 4.0
		mb.cyl("chrome", 0.04, 0.04, 0.08, Vector3(cos(a) * 0.07, 0.36 + sin(a) * 0.07, 1.16), Vector3(90, 0, 0), 8)
	mb.box("carbon", Vector3(0.7, 0.03, 0.14), Vector3(0, 0.53, 1.08), Vector3(-10, 0, 0))  # ducktail flap
	for s in [-1.0, 1.0]:
		mb.cyl("headlight", 0.06, 0.06, 0.03, Vector3(s * 0.34, 0.4, -1.12), Vector3(90, 0, 0), 10)
		mb.cyl("headlight", 0.045, 0.045, 0.03, Vector3(s * 0.46, 0.38, -1.1), Vector3(90, 0, 0), 10)
		mb.cyl("taillight", 0.05, 0.05, 0.03, Vector3(s * 0.38, 0.44, 1.14), Vector3(90, 0, 0), 10)
	return finish(r[0], mb)

## British supercar: teardrop glass canopy, deep side scoops, sharp lamp slashes, active wing.
func _albion() -> Node3D:
	var r: Array = base("Albion", Color(0.98, 0.45, 0.05))
	var mb: BM.MeshBuilder = r[1]
	prism(mb, "paint", PackedVector2Array([Vector2(-1.15, 0.2), Vector2(-1.16, 0.34), Vector2(-0.55, 0.5),
		Vector2(0.8, 0.54), Vector2(1.15, 0.46), Vector2(1.15, 0.22)]), 1.2, 1.3, 0.25)
	prism(mb, "glass", PackedVector2Array([Vector2(-0.65, 0.48), Vector2(-0.2, 0.78), Vector2(0.35, 0.78),
		Vector2(0.85, 0.52)]), 0.9, 0.6, 0.4)
	for s in [-1.0, 1.0]:
		mb.box("carbon", Vector3(0.06, 0.22, 0.42), Vector3(s * 0.64, 0.4, 0.15), Vector3(0, s * 8.0, 0))
		mb.box("headlight", Vector3(0.26, 0.03, 0.04), Vector3(s * 0.36, 0.36, -1.12), Vector3(0, s * 15.0, s * 18.0))
		mb.box("taillight", Vector3(0.36, 0.03, 0.03), Vector3(s * 0.28, 0.48, 1.15), Vector3(0, 0, -s * 8.0))
	mb.box("carbon", Vector3(0.95, 0.03, 0.2), Vector3(0, 0.62, 1.06), Vector3(-14, 0, 0))  # active wing
	mb.box("carbon", Vector3(1.0, 0.05, 0.25), Vector3(0, 0.22, -1.1))
	return finish(r[0], mb)

## Meme car: a cartoon boxy white convertible with big round "eye" headlamps and a grin grille.
func _letsgo() -> Node3D:
	var r: Array = base("LetsGo", Color(0.95, 0.95, 0.93), {"interior": BM.mat(Color(0.55, 0.12, 0.1), 0.0, 0.7)})
	var mb: BM.MeshBuilder = r[1]
	prism(mb, "paint", PackedVector2Array([Vector2(-1.12, 0.22), Vector2(-1.12, 0.62), Vector2(1.12, 0.62),
		Vector2(1.12, 0.22)]), 1.26, 1.26, 0.04)  # a box on wheels
	mb.box("interior", Vector3(1.1, 0.06, 1.3), Vector3(0, 0.6, 0.2))  # open top: red seats
	for z in [-0.05, 0.55]:
		mb.box("interior", Vector3(0.8, 0.3, 0.12), Vector3(0, 0.76, z))
	mb.box("chrome", Vector3(1.16, 0.32, 0.03), Vector3(0, 0.8, -0.58), Vector3(-20, 0, 0))  # windscreen frame
	mb.box("glass", Vector3(1.1, 0.28, 0.02), Vector3(0, 0.8, -0.57), Vector3(-20, 0, 0))
	for s in [-1.0, 1.0]:  # big round cartoon eyes
		mb.cyl("headlight", 0.14, 0.14, 0.04, Vector3(s * 0.3, 0.46, -1.13), Vector3(90, 0, 0), 16)
		mb.cyl("carbon", 0.05, 0.05, 0.05, Vector3(s * 0.3, 0.48, -1.15), Vector3(90, 0, 0), 10)
		mb.box("taillight", Vector3(0.16, 0.12, 0.03), Vector3(s * 0.38, 0.45, 1.13))
	mb.box("chrome", Vector3(0.5, 0.05, 0.03), Vector3(0, 0.3, -1.14))  # grin
	mb.box("chrome", Vector3(0.08, 0.05, 0.03), Vector3(-0.27, 0.33, -1.14), Vector3(0, 0, 30))
	mb.box("chrome", Vector3(0.08, 0.05, 0.03), Vector3(0.27, 0.33, -1.14), Vector3(0, 0, -30))
	return finish(r[0], mb, 0.42, 1.6)
