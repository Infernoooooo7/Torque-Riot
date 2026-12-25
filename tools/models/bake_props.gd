extends SceneTree
## Bake phone-sized props from Poly Haven scans (realism stage 1, 0.14.0).
## Run: $GODOT --headless --path . --script res://tools/models/bake_props.gd
## For every slug below: load the imported glTF scene, merge its meshes (transforms baked in), generate
## LODs with Godot's simplifier and keep the level nearest the triangle budget; save
## assets/models/<slug>/<slug>_prop.res with copies of the materials, which still point at the
## imported (GPU-compressed) textures, so the full-detail scan never has to ship.

const BUDGET := {  ## slug -> target triangles (the scans' normal maps keep the surface detail)
	"old_tyre": 500, "barrel_03": 900, "wooden_crate_02": 1200, "industrial_pastic_container": 1500,
	"concrete_road_barrier_02": 1600, "old_military_crate": 2000, "plastic_crate_01": 1500,
	"rock_moss_set_01": 5000, "dead_tree_trunk": 3500, "tree_stump_01": 2500, "quiver_tree_01": 7000,
	"namaqualand_rocks_01": 4000, "moon_rock_01": 2000, "moon_rock_03": 1500, "rock_face_01": 5000,
	"rusted_wheel_rim_01": 1500, "covered_car": 4000, "tool_cart": 3500, "painted_wooden_bench": 630,
"modular_street_seating": 3500, "street_lamp_02": 3000,
	"service_pistol": 2500, "bolt_action_rifle_7_62": 1500, "ammo_box": 800}  ## 0.14.3: turret guns

## Parts of a scan to leave out (node name ends with / contains): the pistol scan holds a second
## pistol, magazines and a loose round beside the one we mount.
const SKIP := {"service_pistol": ["_b", "magazine", "bullet"]}

func _init() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	for slug: String in BUDGET:
		if only != "" and slug != only:
			continue
		var tris := bake(slug, int(BUDGET[slug]))
		print("BAKE %s -> %d triangles" % [slug, tris])
	quit()

static func bake(slug: String, target: int) -> int:
	var scene: Node = (load("res://assets/models/%s/%s_2k.gltf" % [slug, slug]) as PackedScene).instantiate()
	# Merge every mesh into one surface per material, transforms baked in.
	var by_mat := {}  # material -> SurfaceTool
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var skip := false
		for part: String in SKIP.get(slug, []):
			skip = skip or String(mi.name).ends_with(part) or (part.length() > 2 and String(mi.name).contains(part))
		if skip:
			continue
		var xf := _global(mi, scene)
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.get_active_material(s)
			if not by_mat.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				by_mat[mat] = st
			(by_mat[mat] as SurfaceTool).append_from(mi.mesh, s, xf)
	var imp := ImporterMesh.new()
	for mat: Material in by_mat:
		var st: SurfaceTool = by_mat[mat]
		st.index()
		var copy := packed(mat) if mat != null else null  # own copy: no link back to the glTF scene
		imp.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, copy)
	imp.generate_lods(25.0, 60.0, [])
	var out := ArrayMesh.new()
	var total := 0
	for s in imp.get_surface_count():
		var arrays := imp.get_surface_arrays(s)
		var base: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var share := float(base.size()) / maxf(1.0, _all_indices(imp))
		var want := int(target * 3 * share)
		var best := base
		for l in imp.get_surface_lod_count(s):
			var idx := imp.get_surface_lod_indices(s, l)
			if idx.size() >= want and idx.size() < best.size():
				best = idx
		arrays = _compact(arrays, best)  # keep only the vertices the chosen level uses
		total += best.size() / 3
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, imp.get_surface_material(s))
	ResourceSaver.save(out, "res://assets/models/%s/%s_prop.res" % [slug, slug], ResourceSaver.FLAG_COMPRESS)
	scene.free()
	return total

## A copy of a scan's material that reads occlusion, roughness and metal from its one picture ("arm") in one go;
## the glTF used that picture for the last two only, and read it twice (graphics brief, effect 5).
static func packed(mat: Material) -> Material:
	var from := mat as StandardMaterial3D
	if from == null or from.roughness_texture == null or not from.roughness_texture.resource_path.contains("_arm_"):
		return mat.duplicate()
	var m := ORMMaterial3D.new()
	var fresh := StandardMaterial3D.new()
	for p in from.get_property_list():
		var is_own: bool = p["usage"] & PROPERTY_USAGE_STORAGE and not p["name"] in ["script", "metallic_texture", "roughness_texture"]
		if is_own and not String(p["name"]).begins_with("resource_") and from.get(p["name"]) != fresh.get(p["name"]):
			m.set(p["name"], from.get(p["name"]))
	m.resource_name = from.resource_name
	m.orm_texture = from.roughness_texture
	m.ao_enabled = true
	return m

## Surface arrays holding only the vertices `indices` reference, re-indexed.
static func _compact(arrays: Array, indices: PackedInt32Array) -> Array:
	var remap := {}
	var order := PackedInt32Array()
	var new_idx := PackedInt32Array()
	for i in indices:
		if not remap.has(i):
			remap[i] = order.size()
			order.append(i)
		new_idx.append(int(remap[i]))
	var out := arrays.duplicate()
	for k in Mesh.ARRAY_MAX:
		var a: Variant = arrays[k]
		if a == null or k == Mesh.ARRAY_INDEX:
			continue
		var per := 4 if k == Mesh.ARRAY_TANGENT else 1
		var src_size: int = a.size()
		if src_size == 0:
			continue
		var dst: Variant = a.duplicate()
		dst.resize(order.size() * per)
		for j in order.size():
			for c in per:
				dst[j * per + c] = a[order[j] * per + c]
		out[k] = dst
	out[Mesh.ARRAY_INDEX] = new_idx
	return out

static func _all_indices(imp: ImporterMesh) -> float:
	var n := 0.0
	for s in imp.get_surface_count():
		n += (imp.get_surface_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
	return n

static func _global(n: Node3D, root: Node) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf
