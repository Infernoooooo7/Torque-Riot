class_name RenderBudget
## 1.0.7: a static estimate of what a scene asks the GPU for, usable headless (tests) where real
## draw-call counters don't exist. Counts every visible geometry node as if nothing were culled:
## "draws" = surfaces of mesh instances + multimesh surfaces + particle emitters, "tris" = LOD0
## triangles (multimesh: per visible instance). An upper bound, used to catch content regressions;
## real per-frame numbers come from the benchmark (src/main/benchmark.gd).

static var _tri_cache: Dictionary = {}  ## Mesh -> triangles

static func mesh_tris(m: Mesh) -> int:
	if m == null:
		return 0
	if _tri_cache.has(m):
		return _tri_cache[m]
	var t := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		t += (idx.size() if not idx.is_empty() else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	_tri_cache[m] = t
	return t

static func estimate(root: Node) -> Dictionary:
	var draws := 0
	var tris := 0
	var meshes := 0
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		if g is MeshInstance3D:
			var m := (g as MeshInstance3D).mesh
			if m == null:
				continue
			draws += m.get_surface_count()
			tris += mesh_tris(m)
			meshes += 1
		elif g is MultiMeshInstance3D:
			var mm := (g as MultiMeshInstance3D).multimesh
			if mm == null or mm.mesh == null:
				continue
			var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			draws += mm.mesh.get_surface_count()
			tris += mesh_tris(mm.mesh) * count
		elif g is CPUParticles3D or g is GPUParticles3D:
			draws += 1
	return {"draws": draws, "tris": tris, "meshes": meshes}
