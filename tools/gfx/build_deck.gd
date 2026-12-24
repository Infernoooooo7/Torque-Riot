extends SceneTree
## Builds data/shader_deck.tres from what the robot wrote down (robot.gd --deck=<file>):
##   godot --headless --path . --script res://tools/gfx/build_deck.gd -- [--missing] <file> [<file>…]
## --missing: only name what the deck lacks

const HARVEST := preload("res://tools/gfx/material_harvest.gd")
const OUT := "res://data/shader_deck.tres"
const FLAGS := Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
const CORNERS: Array[Vector3] = [Vector3.ZERO, Vector3.RIGHT, Vector3.UP]

func _init() -> void:
	var looks := {}
	var shapes := {}  # key -> {shape: how often}
	var all := {}  # shape -> how often
	var paths := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	for path: String in paths:
		var read: Variant = str_to_var(FileAccess.get_file_as_string(path))
		if not read is Dictionary:
			push_error("no notes in " + path)
			quit(1)
			return
		var part: Dictionary = read
		looks.merge(part["looks"])
		for k: String in part["shapes"]:
			var had: Dictionary = shapes.get_or_add(k, {})
			for s: String in part["shapes"][k]:
				had[s] = int(had.get(s, 0)) + int(part["shapes"][k][s])
				all[s] = int(all.get(s, 0)) + int(part["shapes"][k][s])
		for code: String in part["nameless"]:
			push_error("a shader made from text in code can't be in the deck:\n" + code)
	if "--missing" in OS.get_cmdline_user_args():
		quit(_missing(looks))
		return
	for f in HARVEST.shader_files("res://src"):
		var look := {ShaderLook.FILE: f}
		if not looks.has(ShaderLook.key(look)):
			print("never met: ", f)
			looks[ShaderLook.key(look)] = look
	var deck := ShaderDeck.new()
	var index := {}
	var keys := looks.keys()
	keys.sort()
	for k: String in keys:
		var s := _most(shapes.get(k, all))
		if not index.has(s):
			index[s] = deck.shapes.size()
			deck.shapes.append(_triangle(s))
		deck.looks.append(looks[k])
		deck.shape_of.append(index[s])
	var err := ResourceSaver.save(deck, OUT)
	print("DECK %d shaders (%d files), %d kinds of mesh, %s" % [deck.looks.size(),
		deck.looks.filter(func(l: Dictionary) -> bool: return l.has(ShaderLook.FILE)).size(), deck.shapes.size(), error_string(err)])
	quit(err)

func _missing(looks: Dictionary) -> int:
	var listed := {}
	for look in (load(OUT) as ShaderDeck).looks:
		listed[ShaderLook.key(look)] = true
	var lacks := looks.keys().filter(func(k: String) -> bool: return not listed.has(k))
	for k: String in lacks:
		print("not in the deck: ", k)
	return mini(lacks.size(), 1)

func _most(counts: Dictionary) -> String:
	var best := ""
	for s: String in counts:
		if best.is_empty() or int(counts[s]) > int(counts[best]):
			best = s
	return best

## One triangle, kept the way a mesh of that format keeps its surface.
func _triangle(shape: String) -> Dictionary:
	var format := shape.get_slice("|", 0).to_int()
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array(CORNERS)
	if format & Mesh.ARRAY_FORMAT_NORMAL:
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	if format & Mesh.ARRAY_FORMAT_TANGENT:
		a[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	if format & Mesh.ARRAY_FORMAT_COLOR:
		a[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	for uv: Array in [[Mesh.ARRAY_FORMAT_TEX_UV, Mesh.ARRAY_TEX_UV], [Mesh.ARRAY_FORMAT_TEX_UV2, Mesh.ARRAY_TEX_UV2]]:
		if format & int(uv[0]):
			a[uv[1]] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	if format & Mesh.ARRAY_FORMAT_BONES:
		a[Mesh.ARRAY_BONES] = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	if format & Mesh.ARRAY_FORMAT_WEIGHTS:
		a[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	if format & Mesh.ARRAY_FORMAT_INDEX:
		a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(shape.get_slice("|", 1).to_int() as Mesh.PrimitiveType, a, [], {}, format & FLAGS)
	if m.surface_get_format(0) != format:
		push_warning("mesh format %d became %d" % [format, m.surface_get_format(0)])
	var s: Dictionary = m.get(&"_surfaces")[0]
	s.erase("material")
	return s
