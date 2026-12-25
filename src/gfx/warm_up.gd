class_name WarmUp
extends Node3D
## The graphics driver builds a pipeline the first time an effect is drawn, and the race jerks meanwhile
## (2.2.3). So everything a match keeps hidden for later (nitro flames, shields, tracers) is drawn once at the
## start, a millimetre wide in front of the camera. The hidden things themselves aren't touched.

const FRAMES := 3
const SIZE := 0.001  ## m
const AHEAD := 1.0  ## m from the camera
const MAX_LOOKS := 80

var _left: int = FRAMES

## Draws each hidden look under `root` once. Returns the node doing it (null: nothing to do).
static func run(root: Node, camera: Camera3D, extra: Array[GeometryInstance3D] = []) -> WarmUp:
	if camera == null or root == null:
		for g in extra:
			g.free()
		return null
	var w := WarmUp.new()
	w.name = "WarmUp"
	w.process_mode = Node.PROCESS_MODE_ALWAYS  # the first-run help may hold the match meanwhile
	var seen := {}
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.is_visible_in_tree() or w.get_child_count() >= MAX_LOOKS:
			continue
		var key := _look(g)
		if key.is_empty() or seen.has(key):
			continue
		seen[key] = true
		w._show(g.duplicate(0) as GeometryInstance3D)
	for g in extra:
		w._show(g)
	if w.get_child_count() == 0:
		w.free()
		return null
	camera.add_child(w)
	w.position = Vector3(0, 0, -AHEAD)
	return w

## What decides the pipeline: the shape's surfaces and the materials on them.
static func _look(g: GeometryInstance3D) -> String:
	var mesh: Mesh = null
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		mesh = (g as MultiMeshInstance3D).multimesh.mesh
	if mesh == null:
		return ""
	var key := "%s %s" % [g.get_class(), mesh.get_rid()]
	if g.material_override != null:
		return key + str(g.material_override.get_rid())
	for i in mesh.get_surface_count():
		var m: Material = (g as MeshInstance3D).get_active_material(i) if g is MeshInstance3D else mesh.surface_get_material(i)
		key += str(m.get_rid()) if m != null else "-"
	return key

func _show(g: GeometryInstance3D) -> void:
	for c in g.get_children():
		c.free()
	var box := g.get_aabb()
	var s := SIZE / maxf(box.get_longest_axis_size(), SIZE)
	g.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), -box.get_center() * s)
	g.visibility_range_begin = 0.0
	g.visibility_range_end = 0.0
	g.visibility_parent = NodePath()
	g.top_level = false
	g.visible = true
	add_child(g)

func _process(_delta: float) -> void:
	_left -= 1
	if _left < 0:
		queue_free()
