extends Node
## What each part of a picture costs: starts a match, stops it after --after seconds, then takes one thing
## away at a time and prints how much faster a frame gets. Software rendering (xvfb-run) shows shares, not a
## phone's milliseconds. Args as for drive_test.gd (--mode=, --track=, --map=, --preset=), --autodrive.

const SETTLE := 7  ## frames: new shader variants compile meanwhile
const SAMPLES := 6

var _scene: Node
var _s: MatchSession
var _after: float = 4.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--after="):
			_after = a.get_slice("=", 1).to_float()
	_scene = (load("res://src/main/drive_test.tscn") as PackedScene).instantiate()
	add_child(_scene)
	_s = _scene.get("session")
	_run.call_deferred()

func _frame() -> float:
	for i in SETTLE:
		await get_tree().process_frame
	var t: Array[float] = []
	for i in SAMPLES:
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		t.append((Time.get_ticks_usec() - t0) / 1000.0)
	return t.min()

func _run() -> void:
	await get_tree().create_timer(_after, true).timeout
	get_tree().paused = true
	for i in 90:  # the reflections are drawn first, a face per frame
		await get_tree().process_frame
	var vp := get_viewport()
	var env := vp.get_camera_3d().get_world_3d().environment
	var full := await _frame()
	print("COST full %.1f ms | draws %d, triangles %d, objects %d" % [full, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
	var rows: Array = []
	var try := func(what: String, off: Callable, on: Callable) -> void:
		var before: float = await _frame()
		off.call()
		var ms: float = await _frame()
		on.call()
		rows.append([minf(before, await _frame()) - ms, what])
	var msaa := vp.msaa_3d
	await try.call("edge smoothing (msaa)", func() -> void: vp.msaa_3d = Viewport.MSAA_DISABLED, func() -> void: vp.msaa_3d = msaa)
	if env != null:
		var glow := env.glow_enabled
		await try.call("glow", func() -> void: env.glow_enabled = false, func() -> void: env.glow_enabled = glow)
		var adj := env.adjustment_enabled
		await try.call("grading", func() -> void: env.adjustment_enabled = false, func() -> void: env.adjustment_enabled = adj)
		var bg := env.background_mode
		await try.call("sky", func() -> void: env.background_mode = Environment.BG_COLOR, func() -> void: env.background_mode = bg)
	var suns: Array[Node] = _scene.find_children("*", "DirectionalLight3D", true, false).filter(func(l: Node) -> bool: return (l as Light3D).shadow_enabled)
	await try.call("sun shadows", func() -> void: for l in suns: (l as Light3D).shadow_enabled = false, func() -> void: for l in suns: (l as Light3D).shadow_enabled = true)
	var kinds := {"lamps": "Light3D", "reflections": "ReflectionProbe", "particles": "GPUParticles3D", "decals": "Decal"}
	for k: String in kinds:
		var nodes: Array[Node] = _scene.find_children("*", kinds[k], true, false).filter(func(n: Node) -> bool: return (n as Node3D).visible and not n is DirectionalLight3D)
		if not nodes.is_empty():
			await try.call("%s (%d)" % [k, nodes.size()], func() -> void: for n in nodes: (n as Node3D).visible = false, func() -> void: for n in nodes: (n as Node3D).visible = true)
	var layers: Array[Node] = get_tree().root.find_children("*", "CanvasLayer", true, false).filter(func(n: Node) -> bool: return (n as CanvasLayer).visible)
	await try.call("display (HUD)", func() -> void: for n in layers: (n as CanvasLayer).visible = false, func() -> void: for n in layers: (n as CanvasLayer).visible = true)
	var cars: Array[Node] = []
	cars.assign(_s.karts.values())
	await try.call("cars (%d)" % cars.size(), func() -> void: for n in cars: (n as Node3D).visible = false, func() -> void: for n in cars: (n as Node3D).visible = true)
	# The world, by material: everything drawn with the same shader goes together.
	var groups := {}
	for n in _s.arena.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or g is GPUParticles3D:
			continue
		var m: Material = g.material_override
		if m == null and g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() > 0:
			m = (g as MeshInstance3D).get_active_material(0)
		if m == null and g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null and (g as MultiMeshInstance3D).multimesh.mesh != null:
			m = (g as MultiMeshInstance3D).multimesh.mesh.surface_get_material(0)
		var key := "none"
		if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
			key = (m as ShaderMaterial).shader.resource_path.get_file().get_basename()
		elif m != null:
			key = "standard" + (" clear" if (m as BaseMaterial3D).transparency != 0 else "")
		if not groups.has(key):
			groups[key] = []
		groups[key].append(g)
	for key: String in groups:
		var all: Array = groups[key]
		await try.call("world: %s (%d)" % [key, all.size()], func() -> void: for g: Node3D in all: g.visible = false, func() -> void: for g: Node3D in all: g.visible = true)
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r: Array in rows:
		print("COST %5.1f%%  %6.1f ms  %s" % [r[0] / full * 100.0, r[0], r[1]])
	get_tree().quit()
