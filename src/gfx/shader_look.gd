class_name ShaderLook
## Names a shader the game draws with (2.14.0). A shader file goes by its path. For its own materials the
## engine writes the shader itself, one for each set of switches, so those go by their switches; colours,
## textures and other values share a shader.

const FILE := "file"
const KIND := "kind"
const VALUES: Array[StringName] = [&"render_priority", &"heightmap_min_layers", &"heightmap_max_layers",
	&"particles_anim_h_frames", &"particles_anim_v_frames"]  ## whole numbers the shader only reads

static var _plain: Dictionary = {}  ## class -> a material nobody has touched

## {} for a material without a shader.
static func of(m: Material) -> Dictionary:
	if m is ShaderMaterial:
		var s := (m as ShaderMaterial).shader
		return {FILE: s.resource_path} if s != null else {}
	if m == null:
		return {}
	var kind := m.get_class()
	if not _plain.has(kind):
		_plain[kind] = ClassDB.instantiate(kind)
	var out := {KIND: kind}
	for p in ClassDB.class_get_property_list(kind):  # not the material's own list: that hides switches it thinks unused
		if not p.usage & PROPERTY_USAGE_STORAGE or not p.type in [TYPE_BOOL, TYPE_INT] or StringName(p.name) in VALUES:
			continue
		var v: Variant = m.get(p.name)
		if v != (_plain[kind] as Material).get(p.name):
			out[str(p.name)] = v
	return out

## The same text for the same shader.
static func key(look: Dictionary) -> String:
	return JSON.stringify(look, "", true)

static func make(look: Dictionary) -> Material:
	if look.has(FILE):
		var own := ShaderMaterial.new()
		own.shader = load(str(look[FILE])) as Shader
		return own
	var m := ClassDB.instantiate(str(look[KIND])) as Material
	for k: String in look:
		if k != KIND:
			m.set(k, look[k])
	return m
