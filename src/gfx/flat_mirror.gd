class_name FlatMirror
extends Node
## Planar reflection (graphics brief, effect 12): the world once more from under one flat surface, at a share of the
## size. Values in data/flat_mirror.tres. Godot has no oblique clip plane, so its camera sees a layer of its own: only
## what stands above the surface is in it. The same layer keeps the sun from casting shadows a second time.
## The picture has no background: sky and baked fronts stay with the surface's own shader.

const LAYER := 1 << 11
const CARS := &"mirrored_cars"
const VALUES: FlatMirrorValues = preload("res://data/flat_mirror.tres")
const FLAT := &"flat_y"  ## meta on a REDLINE mesh: a surface that mirrors, at this height
const BY_THE_ROAD: PackedStringArray = ["Road", "Barrier", "Verge", "River"]  ## large, but never seen in a lake
const ON_COVER: PackedStringArray = ["Boards", "TallSigns", "DockBoxes"]  ## what cities put on RIOT's cover
const MARK_EVERY := 6  ## frames between two cars looked through for new parts
const LAST := 1000  ## after everything that moves the camera

var view: SubViewport
var _arena: GreyboxArena
var _cam: Camera3D
var _env: Environment
var _surfaces: Array[Dictionary] = []  ## {mat, y, node (its own size tells when it is in sight) or null}
var _on: int = -1
var _wanted: bool = false
var _tick: int = 0

static func lay(arena: GreyboxArena) -> void:
	var m := FlatMirror.new()
	m.name = "FlatMirror"
	m._arena = arena
	m.process_priority = LAST
	m._find()
	if m._surfaces.is_empty():
		m.free()
		return
	arena.add_child(m)

func _find() -> void:
	var road := _arena as RaceTrack
	var world: RedlineWorld = (_arena as RedlineTrack).world if _arena is RedlineTrack else null
	if world != null:
		for n in world.root.get_children():
			if n.has_meta(FLAT):
				_surfaces.append({"mat": (n as MeshInstance3D).material_override, "y": float(n.get_meta(FLAT)), "node": n})
	elif not _arena is RedlineTrack:
		var mat: ShaderMaterial = road._road_mat if road != null else _arena._floor_mat
		if mat != null:
			_surfaces.append({"mat": mat, "y": 0.0, "node": null})

func active() -> bool:
	return _on >= 0

func _ready() -> void:
	GraphicsSettings.changed.connect(_on_graphics)
	_on_graphics(GraphicsSettings.current)

func _on_graphics(p: GraphicsPreset) -> void:
	_wanted = p != null and p.flat_mirror
	if _wanted and view == null:
		_build()
	if view != null:
		view.msaa_3d = get_viewport().msaa_3d  # the same pipelines as the world's
	if not _wanted:
		_show(-1)

func _build() -> void:
	view = SubViewport.new()
	view.transparent_bg = true
	view.positional_shadow_atlas_size = 0
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.gui_disable_input = true
	add_child(view)
	_env = _arena._env.duplicate()
	_env.background_mode = Environment.BG_CLEAR_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if _env.ambient_light_source == Environment.AMBIENT_SOURCE_BG else _env.ambient_light_source
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.tonemap_exposure = 1.0
	_env.glow_enabled = false
	_env.adjustment_enabled = false
	_cam = Camera3D.new()
	_cam.cull_mask = LAYER
	_cam.environment = _env
	view.add_child(_cam)
	_arena._moon.shadow_caster_mask &= ~LAYER
	_mark_scenery()

## Cover stands on RIOT's floor; round a lake it is the land and the peaks.
func _mark_scenery() -> void:
	if _arena is RedlineTrack:
		var skip := _surfaces.map(func(s: Dictionary) -> Node: return s["node"])
		for g in (_arena as RedlineTrack).world.root.find_children("*", "MeshInstance3D", true, false):
			if skip.has(g) or Array(BY_THE_ROAD).any(func(id: String) -> bool: return String(g.name).begins_with(id)):
				continue
			if _solid(g as MeshInstance3D) and _box(g as MeshInstance3D).get_longest_axis_size() >= VALUES.scenery_from:
				(g as MeshInstance3D).layers |= LAYER
	elif not _arena is RaceTrack:
		for id in ["Container", "Ramp", "FloodPole", "Wall"]:
			for b in ThemeKit.bodies(_arena, id):
				_mark(b)
		for id in ON_COVER:
			for g in _arena.find_children(id + "_*", "MultiMeshInstance3D", true, false):
				(g as MultiMeshInstance3D).layers |= LAYER

static func _box(g: MeshInstance3D) -> AABB:
	return g.global_transform * g.get_aabb()

## Nothing see-through: mist, glass and glows aren't worth a second look.
static func _solid(g: MeshInstance3D) -> bool:
	if g.mesh == null or g.mesh.get_surface_count() == 0:
		return false
	var m := g.get_active_material(0)
	if m is ShaderMaterial:
		var code := (m as ShaderMaterial).shader.code
		return not (code.contains("blend_add") or code.contains("ALPHA =") or code.contains("blend_mul"))
	return m == null or (m as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED

static func _mark(n: Node) -> void:
	for g in n.find_children("*", "MeshInstance3D", true, false):
		if not String(g.name).contains("Shadow"):
			(g as MeshInstance3D).layers |= LAYER

func _process(_delta: float) -> void:
	if not _wanted:
		return
	var eye := get_viewport().get_camera_3d()
	_show(_pick(eye) if eye != null else -1)
	if _on < 0:
		return
	_follow(eye)
	_tick += 1
	var cars := get_tree().get_nodes_in_group(CARS)
	if not cars.is_empty() and _surfaces[_on]["node"] == null and (_tick < cars.size() or _tick % MARK_EVERY == 0):
		_mark(cars[_tick % cars.size() if _tick < cars.size() else (_tick / MARK_EVERY) % cars.size()])

## One surface at a time: the first that is wet, or in sight.
func _pick(eye: Camera3D) -> int:
	for i in _surfaces.size():
		var s := _surfaces[i]
		if eye.global_position.y <= float(s["y"]) + 0.05:
			continue
		if s["node"] == null:
			var wet: Variant = (s["mat"] as ShaderMaterial).get_shader_parameter("wetness")
			if wet != null and float(wet) >= VALUES.wet_from:
				return i
		elif _in_sight(eye, _box(s["node"])):
			return i
	return -1

func _in_sight(eye: Camera3D, box: AABB) -> bool:
	var near := eye.global_position.clamp(box.position, box.end)
	if near.distance_to(eye.global_position) > VALUES.lake_far:
		return false
	for plane in eye.get_frustum():
		if plane.distance_to(box.get_support(-plane.normal)) > 0.0:
			return false
	return true

func _show(which: int) -> void:
	if which == _on:
		return
	if _on >= 0:
		(_surfaces[_on]["mat"] as ShaderMaterial).set_shader_parameter("flat_on", 0.0)
	_on = which
	if view != null:
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if which >= 0 else SubViewport.UPDATE_DISABLED
	if which >= 0:
		var mat: ShaderMaterial = _surfaces[which]["mat"]
		mat.set_shader_parameter("flat_tex", view.get_texture())
		mat.set_shader_parameter("flat_gain", VALUES.ground_gain if _surfaces[which]["node"] == null else 1.0)
		mat.set_shader_parameter("flat_on", VALUES.strength)
		RenderingServer.global_shader_parameter_set(&"flat_y", float(_surfaces[which]["y"]))

## Below the surface, looking up as far as the eye looks down. Turned upside down instead of mirrored, so no face is
## inside out; the shader reads the picture from the bottom up.
func _follow(eye: Camera3D) -> void:
	var size := Vector2i(get_viewport().get_visible_rect().size * get_viewport().get_screen_transform().get_scale() * VALUES.share)
	size = size.max(Vector2i(16, 16))
	if view.size != size:
		view.size = size
	var y: float = _surfaces[_on]["y"]
	var b := eye.global_basis.orthonormalized()
	var flip := Vector3(1, -1, 1)
	var o := eye.global_position
	_cam.global_transform = Transform3D(Basis(b.x * flip, -b.y * flip, b.z * flip), Vector3(o.x, 2.0 * y - o.y, o.z))
	_cam.fov = eye.fov
	_cam.near = eye.near
	_cam.far = eye.far
	_cam.keep_aspect = eye.keep_aspect
	_cam.h_offset = eye.h_offset
	_cam.v_offset = -eye.v_offset
	var env := _arena._env
	_env.fog_density = env.fog_density
	_env.fog_light_color = env.fog_light_color
	_env.fog_light_energy = env.fog_light_energy
	_env.ambient_light_energy = env.ambient_light_energy
	_env.background_energy_multiplier = env.background_energy_multiplier
