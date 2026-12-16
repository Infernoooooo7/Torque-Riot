class_name RenderBudget
## 1.0.7: a static estimate of what a scene asks the GPU for, usable headless (tests) where real
## draw-call counters don't exist. Counts every visible geometry node as if nothing were culled:
## "draws" = surfaces of mesh instances + multimesh surfaces + particle emitters, "tris" = LOD0
## triangles (multimesh: per visible instance). An upper bound, used to catch content regressions;
## real per-frame numbers come from the benchmark (src/main/benchmark.gd).
## 1.0.27: given a camera position, it also applies visibility ranges and HLOD visibility parents the
## way the renderer does (the cars' far level of detail, CarLod); without one, every visible node counts.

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

static func estimate(root: Node, camera: Variant = null) -> Dictionary:
	var draws := 0
	var tris := 0
	var meshes := 0
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		if camera != null and not drawn_from(g, camera as Vector3):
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

## Is `g` drawn with the camera at `camera` (world)? Like RendererSceneCull: visible, inside its own visibility
## range, and every visibility parent up the chain hidden by being closer than its range begin (a
## parent hidden with `visible` drops out of the chain). Distances to AABB centres; no hysteresis.
static func drawn_from(g: GeometryInstance3D, camera: Vector3) -> bool:
	if not g.is_visible_in_tree():
		return false
	var d := _distance(g, camera)
	if g.visibility_range_end > 0.0 and d > g.visibility_range_end:
		return false
	if g.visibility_range_begin > 0.0 and d < g.visibility_range_begin:
		return false
	var p := visibility_parent_of(g)
	while p != null and p.is_visible_in_tree():
		if p.visibility_range_begin <= 0.0 or _distance(p, camera) >= p.visibility_range_begin:
			return false
		p = visibility_parent_of(p)
	return true

## The GeometryInstance3D a node's visibility hangs off: its own visibility_parent, else the nearest
## Node3D ancestor's (Node3D passes it down), else null.
static func visibility_parent_of(n: Node) -> GeometryInstance3D:
	var cur := n
	while cur is Node3D:
		var path: NodePath = (cur as Node3D).visibility_parent
		if not path.is_empty():
			return cur.get_node_or_null(path) as GeometryInstance3D
		cur = cur.get_parent()
	return null

static func _distance(g: GeometryInstance3D, camera: Vector3) -> float:
	return camera.distance_to((g.global_transform * g.get_aabb()).get_center())
