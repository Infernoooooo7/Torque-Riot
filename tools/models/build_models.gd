extends SceneTree
## Builds the project's own 3D models from merged primitives and exports them to assets/models/*.glb
## (Godot generates LODs on import). Run: godot --headless --path . --script res://tools/models/build_models.gd
## Models (owner's choice, ledgered as license "original"): scrap kart (detachable hull plates as
## separate nodes), shipping container, gantry crane, floodlight tower.

const OUT := "res://assets/models/"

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

	## `regen_normals` = false keeps the normals each part came with (smooth lofted car bodies).
	func build(node_name: String, regen_normals: bool = true) -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		for key: String in parts:
			var st: SurfaceTool = parts[key]
			if regen_normals:
				st.generate_normals()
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
		var wb := MeshBuilder.new()
		wb.material("rubber", mat(Color(0.05, 0.05, 0.05), 0.0, 0.9))
		wb.material("rim", mat(Color(0.35, 0.35, 0.37), 0.9, 0.4))
		wb.cyl("rubber", 0.28, 0.28, 0.24, Vector3.ZERO, Vector3(0, 0, 90), 18)
		wb.cyl("rim", 0.16, 0.16, 0.26, Vector3.ZERO, Vector3(0, 0, 90), 10)
		var w := wb.build(spec[0])
		w.position = Vector3(spec[1], 0.28, spec[2])
		root.add_child(w)
	return root

# ------------------------------------------------------------------ 20 ft container (6.06 x 2.59 x 2.44 m)
func _container() -> Node3D:
	var root := Node3D.new()
	root.name = "ShippingContainer"
	var mb := MeshBuilder.new()
	mb.material("steel", mat(Color(0.55, 0.32, 0.2), 0.6, 0.6))
	mb.material("frame", mat(Color(0.2, 0.2, 0.21), 0.8, 0.5))
	var L := 6.06
	var H := 2.59
	var W := 2.44
	mb.box("steel", Vector3(L - 0.1, H - 0.2, W - 0.12), Vector3(0, H * 0.5, 0))
	# Corrugation ribs on the long sides
	var ribs := 24
	for i in ribs:
		var x := -L * 0.5 + 0.2 + i * (L - 0.4) / (ribs - 1)
		for side in [-1, 1]:
			mb.box("steel", Vector3(0.1, H - 0.3, 0.05), Vector3(x, H * 0.5, side * (W * 0.5 - 0.04)))
	# Corner posts and rails
	for x in [-L * 0.5 + 0.06, L * 0.5 - 0.06]:
		for z in [-W * 0.5 + 0.06, W * 0.5 - 0.06]:
			mb.box("frame", Vector3(0.14, H, 0.14), Vector3(x, H * 0.5, z))
	for y in [0.07, H - 0.07]:
		for z in [-W * 0.5 + 0.06, W * 0.5 - 0.06]:
			mb.box("frame", Vector3(L, 0.14, 0.14), Vector3(0, y, z))
	# Door end: lock bars
	for z in [-0.7, -0.35, 0.35, 0.7]:
		mb.cyl("frame", 0.025, 0.025, H - 0.3, Vector3(L * 0.5 + 0.03, H * 0.5, z), Vector3.ZERO, 6)
	root.add_child(mb.build("Container"))
	return root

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
