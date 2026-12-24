extends RefCounted
## Collects every shader that is drawn with, by name (ShaderLook), and the kinds of mesh it is drawn on.
## tools/robot/robot.gd --deck=<file> uses it on a tour of the game; tools/gfx/build_deck.gd makes the deck.

const FIXED := {"vertex_color_use_as_albedo": true, "vertex_color_is_srgb": true}  ## what the engine sets for 3D text

var looks: Dictionary = {}  ## key -> look
var shapes: Dictionary = {}  ## key -> {"format|primitive": how often}
var nameless: Dictionary = {}  ## shaders made from text in code: the deck can't hold them
var _seen: Dictionary = {}  ## material id -> key, during one look around
var _formats: Dictionary = {}  ## mesh id and surface -> "format|primitive"

static func shader_files(folder: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for d in DirAccess.get_directories_at(folder):
		out.append_array(shader_files(folder.path_join(d)))
	for f in DirAccess.get_files_at(folder):
		if f.get_extension() == "gdshader":
			out.append(folder.path_join(f))
	return out

func take(root: Node) -> void:
	_seen.clear()  # a material's switches may be thrown between two looks
	_walk(root)

func _walk(n: Node) -> void:
	node(n)
	for c in n.get_children(true):
		_walk(c)

func node(n: Node) -> void:
	if n is CanvasItem:
		_add((n as CanvasItem).material, null, 0)
	elif n is WorldEnvironment:
		_sky((n as WorldEnvironment).environment)
	elif n is Camera3D:
		_sky((n as Camera3D).environment)
	elif n is Label3D:
		_text(n as Label3D)
	elif n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		var mesh: Mesh = null
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
		elif g is CPUParticles3D:
			mesh = (g as CPUParticles3D).mesh
		if mesh == null:
			return
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i)
			_add(m, mesh, i)  # drawn or not: loading the mesh compiles it
			if g is MeshInstance3D and (g as MeshInstance3D).get_surface_override_material_count() > i:
				_add((g as MeshInstance3D).get_surface_override_material(i), mesh, i)
			_add(g.material_override, mesh, i)
			_add(g.material_overlay, mesh, i)

func _sky(e: Environment) -> void:
	if e != null and e.sky != null:
		_add(e.sky.sky_material, null, 0)

func _add(m: Material, mesh: Mesh, surface: int) -> void:
	while m != null:
		var id := m.get_instance_id()
		var k: String = _seen.get(id, "")
		if not _seen.has(id):
			k = _name(m)
			_seen[id] = k
		if not k.is_empty() and mesh != null:
			var shape := _shape(mesh, surface)
			var had: Dictionary = shapes.get_or_add(k, {})
			had[shape] = int(had.get(shape, 0)) + 1
		m = m.next_pass if m is ShaderMaterial or m is BaseMaterial3D else null

func _name(m: Material) -> String:
	var look := ShaderLook.of(m)
	if look.is_empty():
		return ""
	if look.has(ShaderLook.FILE) and not str(look[ShaderLook.FILE]).ends_with(".gdshader"):
		nameless[(m as ShaderMaterial).shader.code.left(200)] = true
		return ""
	var k := ShaderLook.key(look)
	looks[k] = look
	return k

func _shape(mesh: Mesh, surface: int) -> String:
	if mesh is ArrayMesh:
		var a := mesh as ArrayMesh
		return "%d|%d" % [a.surface_get_format(surface), a.surface_get_primitive_type(surface)]
	var at := "%d.%d" % [mesh.get_instance_id(), surface]
	if not _formats.has(at):  # reads the mesh back: once each
		var s := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
		_formats[at] = "%d|%d" % [int(s.get("format", 0)), int(s.get("primitive", Mesh.PRIMITIVE_TRIANGLES))]
	return _formats[at]

## The engine makes the material of 3D text itself (BaseMaterial3D::get_material_for_2d).
func _text(l: Label3D) -> void:
	for outline: bool in [false, true]:
		var m := StandardMaterial3D.new()
		for k: String in FIXED:
			m.set(k, FIXED[k])
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if l.shaded else BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR,
			BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS, BaseMaterial3D.TRANSPARENCY_ALPHA_HASH][l.alpha_cut]
		m.cull_mode = BaseMaterial3D.CULL_DISABLED if l.double_sided else BaseMaterial3D.CULL_BACK
		m.no_depth_test = l.no_depth_test
		m.fixed_size = l.fixed_size
		m.texture_repeat = false
		m.texture_filter = l.texture_filter
		m.alpha_antialiasing_mode = l.alpha_antialiasing_mode
		if l.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
			m.billboard_keep_scale = true
			m.billboard_mode = l.billboard
		if outline and l.outline_size == 0:
			continue
		_name(m)

func save(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(var_to_str({"looks": looks, "shapes": shapes, "nameless": nameless}))
