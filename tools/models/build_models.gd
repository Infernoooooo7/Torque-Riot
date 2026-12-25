extends SceneTree
## Builds the project's own 3D models from merged primitives and exports them to assets/models/*.glb
## (Godot generates LODs on import). Run: godot --headless --path . --script res://tools/models/build_models.gd
## Models (owner's choice, ledgered as license "original"): scrap kart (detachable hull plates as
## separate nodes), shipping container, gantry crane, floodlight tower.

const OUT := "res://assets/models/"
const Lathe := preload("res://tools/models/lathe.gd")
const Shade := preload("res://tools/models/bake_shade.gd")
const KART_BUDGET := 9000  ## triangles
const KART_WHEEL := Vector2(0.28, 0.24)  ## radius, width
const KART_WHEEL_SEGS := 28
## Steel wheel (radius / R, x / width; outer face at +x): lip, barrel, dished centre, hub.
const KART_RIM := [
	Vector3(0.69, 0.38, 0.0), Vector3(0.735, 0.43, 0.0), Vector3(0.75, 0.47, 0.0), Vector3(0.735, 0.495, 0.0),
	Vector3(0.7, 0.5, 0.0), Vector3(0.655, 0.475, 0.0), Vector3(0.625, 0.4, 0.0), Vector3(0.6, 0.2, 0.0),
	Vector3(0.56, 0.14, 0.0), Vector3(0.44, 0.12, 0.0), Vector3(0.36, 0.24, 0.0), Vector3(0.2, 0.28, 0.0)]
const KART_HUB := [Vector3(0.2, 0.28, 0.0), Vector3(0.19, 0.4, 0.0), Vector3(0.14, 0.45, 0.0), Vector3(0.0, 0.46, 0.0)]
const KART_BACK := [Vector3(0.0, -0.3, 0.0), Vector3(0.72, -0.3, 0.0)]
const KART_NUTS := 5

## Accumulates primitives per material key and merges them into one ArrayMesh (few draw calls).
class MeshBuilder:
	var parts: Dictionary = {}  ## key -> SurfaceTool
	var mats: Dictionary = {}  ## key -> Material

	func material(key: String, m: Material) -> void:
		m.resource_name = key  # glTF keeps material names: the game finds "paint"/"plate"/"taillight" by them
		mats[key] = m

	func add(key: String, prim: Mesh, xf: Transform3D) -> void:
		if not parts.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			parts[key] = st
		(parts[key] as SurfaceTool).append_from(prim, 0, xf)

	func box(key: String, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
		var b := BoxMesh.new()
		b.size = size
		add(key, b, Transform3D(Basis.from_euler(rot_deg * PI / 180.0), pos))

	func cyl(key: String, r_top: float, r_bot: float, h: float, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, sides: int = 12) -> void:
		var c := CylinderMesh.new()
		c.top_radius = r_top
		c.bottom_radius = r_bot
		c.height = h
		c.radial_segments = sides
		c.rings = 1
		add(key, c, Transform3D(Basis.from_euler(rot_deg * PI / 180.0), pos))

	## Every part keeps its own normals: plates are flat, tubes and lofts are smooth.
	func build(node_name: String) -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		for key: String in parts:
			var st: SurfaceTool = parts[key]
			st.generate_tangents()
			st.commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, mats.get(key))
			mesh.surface_set_name(mesh.get_surface_count() - 1, key)
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = mesh
		return mi

static func mat(albedo: Color, metallic: float, roughness: float, emission: Color = Color.BLACK, energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = roughness
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	return m

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var built := [_kart(), _container(), _crane(), _tower()]
	for root: Node3D in built:
		if root == built[0]:
			Shade.work_in(root, KART_BUDGET)
		var path := OUT + root.name.to_snake_case() + ".glb"
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_scene(root, state)
		if err == OK:
			err = doc.write_to_filesystem(state, path)
		print("MODEL %s -> %s (%s)" % [root.name, path, error_string(err)])
		root.free()
	quit()

# ------------------------------------------------------------------ scrap kart (~1.3 x 0.9 x 2.0 m)
func _kart() -> Node3D:
	var root := Node3D.new()
	root.name = "ScrapKart"
	var mb := MeshBuilder.new()
	mb.material("frame", mat(Color(0.16, 0.16, 0.17), 0.8, 0.55))
	mb.material("paint", mat(Color(0.55, 0.5, 0.45), 0.4, 0.5))
	mb.material("engine", mat(Color(0.3, 0.28, 0.26), 0.9, 0.35))
	mb.material("rust", mat(Color(0.42, 0.22, 0.12), 0.3, 0.85))
	mb.material("headlight", mat(Color(1, 0.95, 0.8), 0.0, 0.2, Color(1.0, 0.93, 0.75), 4.0))
	mb.material("taillight", mat(Color(0.6, 0.05, 0.02), 0.0, 0.3, Color(1.0, 0.1, 0.05), 3.0))
	# Ladder frame + floor pan
	mb.box("frame", Vector3(0.12, 0.1, 1.9), Vector3(-0.42, 0.32, 0))
	mb.box("frame", Vector3(0.12, 0.1, 1.9), Vector3(0.42, 0.32, 0))
	for z in [-0.85, -0.3, 0.3, 0.85]:
		mb.box("frame", Vector3(0.96, 0.08, 0.08), Vector3(0, 0.32, z))
	mb.box("paint", Vector3(0.9, 0.05, 1.7), Vector3(0, 0.38, 0.05))
	# Welded nose: angled plates
	mb.box("paint", Vector3(0.95, 0.06, 0.5), Vector3(0, 0.5, -0.82), Vector3(-25, 0, 0))
	mb.box("rust", Vector3(0.7, 0.05, 0.3), Vector3(0.05, 0.6, -0.62), Vector3(-12, 4, 0))
	mb.box("frame", Vector3(1.1, 0.14, 0.12), Vector3(0, 0.36, -1.02))  # push bar
	# Seat tub + roll hoop
	mb.box("paint", Vector3(0.62, 0.35, 0.55), Vector3(0, 0.58, 0.18))
	mb.box("frame", Vector3(0.5, 0.45, 0.08), Vector3(0, 0.78, 0.45), Vector3(-10, 0, 0))
	for x in [-0.33, 0.33]:
		mb.cyl("frame", 0.035, 0.035, 0.75, Vector3(x, 0.95, 0.52))
	mb.cyl("frame", 0.035, 0.035, 0.7, Vector3(0, 1.32, 0.52), Vector3(0, 0, 90))
	# Exposed engine at the back
	mb.box("engine", Vector3(0.5, 0.32, 0.38), Vector3(0, 0.6, 0.72))
	for i in 3:
		mb.cyl("engine", 0.06, 0.06, 0.18, Vector3(-0.15 + i * 0.15, 0.82, 0.72), Vector3.ZERO, 8)
	mb.cyl("frame", 0.05, 0.05, 0.6, Vector3(0.22, 0.62, 1.0), Vector3(70, 0, 0), 8)  # exhaust
	mb.cyl("frame", 0.05, 0.05, 0.6, Vector3(-0.22, 0.62, 1.0), Vector3(70, 0, 0), 8)
	# Lights
	for x in [-0.36, 0.36]:
		mb.cyl("frame", 0.1, 0.1, 0.08, Vector3(x, 0.66, -0.78), Vector3(90, 0, 0), 10)
		mb.cyl("headlight", 0.085, 0.085, 0.02, Vector3(x, 0.66, -0.83), Vector3(90, 0, 0), 10)
		mb.box("taillight", Vector3(0.16, 0.07, 0.03), Vector3(x, 0.5, 0.97))
	root.add_child(mb.build("Body"))
	# Detachable hull plates (left/right armour): separate nodes so the game can knock them off.
	for side in [-1, 1]:
		var pb := MeshBuilder.new()
		pb.material("plate", mat(Color(0.5, 0.46, 0.4), 0.5, 0.45))
		pb.material("bolt", mat(Color(0.7, 0.7, 0.72), 1.0, 0.3))
		pb.box("plate", Vector3(0.05, 0.32, 1.15), Vector3.ZERO, Vector3(0, 0, -8 * side))
		for z in [-0.45, 0.0, 0.45]:
			for y in [-0.1, 0.1]:
				pb.cyl("bolt", 0.02, 0.02, 0.03, Vector3(0.03 * side, y, z), Vector3(0, 0, 90), 6)
		var plate := pb.build("HullPlate%s" % ("L" if side < 0 else "R"))
		plate.position = Vector3(0.53 * side, 0.55, 0.0)
		root.add_child(plate)
	# Wheels (separate nodes: steer/spin)
	for spec: Array in [["WheelFL", -0.68, -0.65], ["WheelFR", 0.68, -0.65], ["WheelRL", -0.68, 0.7], ["WheelRR", 0.68, 0.7]]:
		var w := _kart_wheel(spec[0], spec[1] > 0.0)
		w.position = Vector3(spec[1], KART_WHEEL.x, spec[2])
		root.add_child(w)
	return root

## Off-road tyre on a dished steel wheel. Built for the right side; left ones are turned round.
func _kart_wheel(wname: String, right: bool) -> MeshInstance3D:
	var wb := MeshBuilder.new()
	wb.material("rubber", mat(Color(0.05, 0.05, 0.05), 0.0, 0.9))
	wb.material("rim", mat(Color(0.35, 0.35, 0.37), 0.9, 0.4))
	var flip := Transform3D() if right else Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	wb.add("rubber", Lathe.turn(Lathe.scaled(Lathe.TYRE_PROFILE, KART_WHEEL), KART_WHEEL_SEGS), flip)
	for part: Array in [KART_RIM, KART_HUB, KART_BACK]:
		wb.add("rim", Lathe.turn(Lathe.scaled(part, KART_WHEEL), KART_WHEEL_SEGS), flip)
	for k in KART_NUTS:
		var nut := CylinderMesh.new()
		nut.top_radius = 0.011
		nut.bottom_radius = 0.013
		nut.height = 0.02
		nut.radial_segments = 6
		nut.rings = 1
		var at := Vector3(0.0, 0.28 * KART_WHEEL.x, 0.0).rotated(Vector3.RIGHT, TAU * k / KART_NUTS)
		at.x = 0.28 * KART_WHEEL.y
		wb.add("rim", nut, flip * Transform3D(Basis(Vector3.BACK, -PI * 0.5), at))
	return wb.build(wname)

# ------------------------------------------------------------------ 20 ft container (6.06 x 2.59 x 2.44 m)
const BOX := Vector3(6.06, 2.59, 2.44)
const RAIL := 0.14  ## m, posts and rails
## Pressed steel sheet, m: outer face, flank, inner face, depth.
const WALL_WAVE := Vector4(0.08, 0.06, 0.078, 0.045)
const DOOR_WAVE := Vector4(0.2, 0.05, 0.18, 0.03)
const ROOF_WAVE := Vector4(0.25, 0.05, 0.22, 0.02)
const CASTING := Vector3(0.18, 0.12, 0.162)

func _container() -> Node3D:
	var root := Node3D.new()
	root.name = "ShippingContainer"
	var mb := MeshBuilder.new()
	mb.material("steel", mat(Color(0.55, 0.32, 0.2), 0.6, 0.6))
	mb.material("frame", mat(Color(0.2, 0.2, 0.21), 0.8, 0.5))
	var half := BOX * 0.5
	var inside := BOX - Vector3.ONE * RAIL  # sheets end inside the rails
	var up := Vector3(0, half.y, 0)
	for side: float in [0.0, PI]:  # long sides
		var turn := Basis(Vector3.UP, side)
		mb.add("steel", _pressed(Vector2(inside.x, inside.y), WALL_WAVE), Transform3D(turn, up + turn * Vector3(0, 0, half.z - 0.01)))
	var ahead := Basis(Vector3.UP, -PI * 0.5)
	mb.add("steel", _pressed(Vector2(inside.z, inside.y), WALL_WAVE), Transform3D(ahead, up + ahead * Vector3(0, 0, half.x - 0.01)))
	mb.add("steel", _pressed(Vector2(inside.x, inside.z), ROOF_WAVE), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, BOX.y - 0.01, 0)))
	var floor_sheet := PlaneMesh.new()
	floor_sheet.size = Vector2(inside.x, inside.z)
	mb.add("steel", floor_sheet, Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0, RAIL * 0.5, 0)))
	# Doors: two leaves pressed crosswise, the seal between them, lock bars with their handles
	var door := Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, PI * 0.5)
	for z: float in [-1.0, 1.0]:
		mb.add("steel", _pressed(Vector2(inside.y, inside.z * 0.5), DOOR_WAVE), Transform3D(door, Vector3(half.x - 0.01, half.y, z * inside.z * 0.25)))
	mb.box("frame", Vector3(0.05, BOX.y - RAIL * 2.0, 0.04), Vector3(half.x - 0.03, half.y, 0))
	for z: float in [-0.75, -0.35, 0.35, 0.75]:
		mb.cyl("frame", 0.02, 0.02, BOX.y - 0.2, Vector3(half.x + 0.02, half.y, z), Vector3.ZERO, 6)
		mb.box("frame", Vector3(0.02, 0.035, 0.34), Vector3(half.x + 0.045, 1.05, z - signf(z) * 0.15))
	# The painted frame, with the castings cranes and lorries hold it by
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			mb.box("steel", Vector3(RAIL, BOX.y, RAIL), Vector3(x * (half.x - 0.06), half.y, z * (half.z - 0.06)))
			for y: float in [CASTING.y * 0.5 - 0.005, BOX.y - CASTING.y * 0.5 + 0.005]:
				mb.box("frame", CASTING, Vector3(x * (half.x - CASTING.x * 0.5 + 0.015), y, z * (half.z - CASTING.z * 0.5 + 0.015)))
	for y: float in [RAIL * 0.5, BOX.y - RAIL * 0.5]:
		for z: float in [-1.0, 1.0]:
			mb.box("steel", Vector3(BOX.x - RAIL, RAIL, RAIL), Vector3(0, y, z * (half.z - 0.07)))
		for x: float in [-1.0, 1.0]:
			mb.box("steel", Vector3(RAIL, RAIL, BOX.z - RAIL), Vector3(x * (half.x - 0.07), y, 0))
	root.add_child(mb.build("Container"))
	return root

## Pressed steel sheet in the XY plane, facing +z, its waves side by side along x. Every face is flat.
static func _pressed(size: Vector2, wave: Vector4) -> ArrayMesh:
	var n := roundi(size.x / (wave.x + wave.z + wave.y * 2.0))
	var fit := size.x / (n * (wave.x + wave.z + wave.y * 2.0))  # whole waves
	var line: PackedVector2Array = [Vector2(-size.x * 0.5, 0.0)]
	var steps: Array[Vector2] = [Vector2(wave.x * 0.5, 0.0)]
	for i in n:
		steps.append_array([Vector2(wave.y, -wave.w), Vector2(wave.z, 0.0), Vector2(wave.y, wave.w),
			Vector2(wave.x * (1.0 if i < n - 1 else 0.5), 0.0)])
	for s in steps:
		line.append(line[-1] + Vector2(s.x * fit, s.y))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		st.set_normal(Vector3(a.y - b.y, 0.0, b.x - a.x).normalized())
		for at: Vector2 in [Vector2(0, -0.5), Vector2(0, 0.5), Vector2(1, 0.5), Vector2(1, -0.5)]:
			var p := a.lerp(b, at.x)
			st.set_uv(Vector2(p.x, -at.y * size.y))
			st.add_vertex(Vector3(p.x, at.y * size.y, p.y))
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_index(i * 4 + k)
	return st.commit()

# ------------------------------------------------------------------ gantry crane (~34 m tall backdrop)
func _crane() -> Node3D:
	var root := Node3D.new()
	root.name = "GantryCrane"
	var mb := MeshBuilder.new()
	mb.material("steel", mat(Color(0.75, 0.55, 0.12), 0.6, 0.55))  # crane yellow, weathered
	mb.material("dark", mat(Color(0.15, 0.15, 0.16), 0.7, 0.6))
	mb.material("warning", mat(Color(0.8, 0.05, 0.03), 0.0, 0.4, Color(1.0, 0.05, 0.02), 6.0))
	var span := 18.0
	var height := 26.0
	for x in [-span * 0.5, span * 0.5]:
		for z in [-5.0, 5.0]:
			mb.box("steel", Vector3(1.0, height, 1.0), Vector3(x, height * 0.5, z))
		for i in 6:  # lattice braces
			var y := 2.0 + i * 4.0
			mb.box("steel", Vector3(0.4, 0.4, 10.0), Vector3(x, y, 0))
			mb.box("steel", Vector3(0.3, 0.3, 11.2), Vector3(x, y + 2.0, 0), Vector3(-22 if i % 2 == 0 else 22, 0, 0))
	mb.box("steel", Vector3(span + 2.0, 1.6, 1.4), Vector3(0, height + 0.8, -5.0))
	mb.box("steel", Vector3(span + 2.0, 1.6, 1.4), Vector3(0, height + 0.8, 5.0))
	mb.box("steel", Vector3(3.0, 2.5, 30.0), Vector3(0, height + 2.6, -6.0))  # boom out over the water
	mb.box("dark", Vector3(3.0, 2.0, 3.0), Vector3(0, height - 0.6, 2.0))  # trolley + cab
	mb.cyl("dark", 0.05, 0.05, 12.0, Vector3(0, height - 7.0, 2.0), Vector3.ZERO, 6)
	mb.box("dark", Vector3(2.6, 0.4, 6.0), Vector3(0, height - 13.2, 2.0))  # spreader
	mb.cyl("warning", 0.25, 0.25, 0.3, Vector3(0, height + 4.1, -20.5), Vector3.ZERO, 8)
	mb.cyl("warning", 0.25, 0.25, 0.3, Vector3(span * 0.5, height + 1.9, 5.0), Vector3.ZERO, 8)
	root.add_child(mb.build("Crane"))
	return root

# ------------------------------------------------------------------ floodlight tower (~12 m)
func _tower() -> Node3D:
	var root := Node3D.new()
	root.name = "FloodlightTower"
	var mb := MeshBuilder.new()
	mb.material("steel", mat(Color(0.32, 0.34, 0.36), 0.8, 0.45))
	mb.material("lamp", mat(Color(1.0, 0.75, 0.45), 0.0, 0.2, Color(1.0, 0.62, 0.25), 8.0))
	var h := 12.0
	for x in [-0.35, 0.35]:
		for z in [-0.35, 0.35]:
			mb.box("steel", Vector3(0.12, h, 0.12), Vector3(x, h * 0.5, z))
	for i in 8:
		var y := 0.8 + i * 1.4
		mb.box("steel", Vector3(0.8, 0.06, 0.06), Vector3(0, y, -0.35), Vector3(0, 0, 30 if i % 2 == 0 else -30))
		mb.box("steel", Vector3(0.8, 0.06, 0.06), Vector3(0, y, 0.35), Vector3(0, 0, -30 if i % 2 == 0 else 30))
	mb.box("steel", Vector3(2.4, 0.15, 0.6), Vector3(0, h + 0.1, 0))
	for x in [-0.8, 0.0, 0.8]:
		mb.box("steel", Vector3(0.6, 0.45, 0.3), Vector3(x, h + 0.45, -0.1), Vector3(-30, 0, 0))
		mb.box("lamp", Vector3(0.5, 0.35, 0.04), Vector3(x, h + 0.38, -0.26), Vector3(-30, 0, 0))
	root.add_child(mb.build("Tower"))
	return root
