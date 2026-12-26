extends SceneTree
## The roadside kit (graphics brief 2, effect 1): the .glb files tools/blender/roadside_kit.py wrote, saved as
## assets/models/roadside/<kind>.res with simpler copies for the distance in them (the engine's mesh LODs).
## Run: $GODOT --headless --path . --script res://tools/models/bake_roadside.gd -- --from=<dir>

func _init() -> void:
	var from := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--from="):
			from = a.substr(7)
	DirAccess.make_dir_recursive_absolute("res://assets/models/roadside")
	for f in DirAccess.get_files_at(from):
		if f.get_extension() != "glb":
			continue
		var kind := f.get_basename()
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		assert(doc.append_from_file(from.path_join(f), state) == OK)
		var scene := doc.generate_scene(state)
		var arrays := []
		for n in [scene] + scene.find_children("*", "", true, false):
			if n is MeshInstance3D:
				arrays = (n as MeshInstance3D).mesh.surface_get_arrays(0)
			elif n is ImporterMeshInstance3D:
				arrays = (n as ImporterMeshInstance3D).mesh.get_surface_arrays(0)
		for k: int in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			arrays[k] = null
		var imp := ImporterMesh.new()
		imp.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		imp.generate_lods(25.0, 60.0, [])
		var out := imp.get_mesh()
		out.resource_name = kind
		var steps := PackedInt32Array([(arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3])
		for l in imp.get_surface_lod_count(0):
			steps.append(imp.get_surface_lod_indices(0, l).size() / 3)
		ResourceSaver.save(out, "res://assets/models/roadside/%s.res" % kind, ResourceSaver.FLAG_COMPRESS)
		print("ROADSIDE %s: triangles near to far %s, box %s" % [kind, steps, out.get_aabb()])
		scene.free()
	quit()
