class_name Ordnance
extends RefCounted
## What the weapons throw, as things rather than glowing balls (2.2): rockets with fins and a burning motor,
## mortar bombs, the Tick Charge, flares, mines and spills. One mesh per kind, shared; a rocket flies along -Z.

const FLAME := preload("res://src/redline/fx/shaders/flame.gdshader")
const SPILL := preload("res://src/shaders/spill.gdshader")
const STEEL := Color(0.34, 0.36, 0.4, 0.4)  ## alpha = roughness (RedlineKit)
const DARK := Color(0.06, 0.065, 0.075, 0.5)
const DANGER := Color(0.95, 0.3, 0.05, 0.45)
const BONE := Color(0.8, 0.78, 0.72, 0.5)
const HOT := Color(1.0, 0.42, 0.08)
const FLARE := Color(1.0, 0.25, 0.55)
const ROCKET_FLAME := 1.5  ## m
const HALO_ROCKET := 1.5  ## m across
const HALO_FLARE := 2.0
const HALO_TICK := 1.3
const BLINK_S := 0.2
const SPILL_LIFT := 0.03  ## m above the ground

static var _meshes: Dictionary = {}
static var _flame_mat: ShaderMaterial
static var _halos: Dictionary = {}

static func rocket() -> Node3D:
	var root := _body("rocket")
	var f := MeshInstance3D.new()
	f.name = "Flame"
	f.mesh = RedlineFxArt.flame(0.5)
	f.material_override = _flame()
	f.position.z = 0.5
	f.scale = Vector3(1, 1, ROCKET_FLAME)
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.set_instance_shader_parameter(&"power", 1.0)
	f.set_instance_shader_parameter(&"fire", 1.0)
	root.add_child(f)
	root.add_child(halo(HOT, HALO_ROCKET, Vector3(0, 0, 0.6)))
	return root

static func shell() -> Node3D:
	var root := _body("shell")
	root.add_child(halo(HOT, HALO_ROCKET, Vector3(0, 0, 0.5)))
	return root

static func mine() -> Node3D:
	return _body("mine")

static func flare() -> Node3D:
	var root := _body("flare")
	var h := halo(FLARE, HALO_FLARE, Vector3(0, 0.62, 0))
	root.add_child(h)
	h.tree_entered.connect(func() -> void:
		var tw := h.create_tween().set_loops()
		tw.tween_property(h, "scale", Vector3.ONE * 1.25, 0.07)
		tw.tween_property(h, "scale", Vector3.ONE * 0.9, 0.09), CONNECT_ONE_SHOT)
	return root

## The Tick Charge, on a car or on the ground; its lamp blinks.
static func tick() -> Node3D:
	var root := _body("tick")
	var h := halo(Color(1.0, 0.2, 0.05), HALO_TICK, Vector3(0, 0.42, 0))
	root.add_child(h)
	h.tree_entered.connect(func() -> void:
		var tw := h.create_tween().set_loops()
		tw.tween_property(h, "scale", Vector3.ONE * 1.6, BLINK_S)
		tw.tween_property(h, "scale", Vector3.ONE * 0.3, BLINK_S), CONNECT_ONE_SHOT)
	return root

## Oil (0), tar (1) or a boost strip (2) lying on the ground, uneven at the edge.
static func spill(look: int, radius: float) -> MeshInstance3D:
	var q := PlaneMesh.new()
	q.size = Vector2.ONE * radius * 2.0
	var m := ShaderMaterial.new()
	m.shader = SPILL
	m.set_shader_parameter("look", look)
	m.set_shader_parameter("noise_tex", RedlineFxArt.noise())
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func halo(color: Color, size: float, at: Vector3) -> MeshInstance3D:
	var key := [color, size]
	if not _halos.has(key):
		var g := Gradient.new()
		g.set_color(0, Color(color, 0.7))
		g.set_color(1, Color(color, 0.0))
		for p: Vector2 in [Vector2(0.12, 0.26), Vector2(0.3, 0.09), Vector2(0.6, 0.02)]:
			g.add_point(p.x, Color(color, p.y))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.albedo_texture = t
		var q := QuadMesh.new()
		q.size = Vector2.ONE * size
		q.material = m
		_halos[key] = q
	var mi := MeshInstance3D.new()
	mi.name = "Halo"
	mi.mesh = _halos[key]
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _flame() -> ShaderMaterial:
	if _flame_mat == null:
		_flame_mat = ShaderMaterial.new()
		_flame_mat.shader = FLAME
		_flame_mat.set_shader_parameter("noise_tex", RedlineFxArt.noise())
	return _flame_mat

static func _body(kind: String) -> Node3D:
	if not _meshes.has(kind):
		_meshes[kind] = RedlineKit.build(_parts(kind))
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = _meshes[kind]
	root.add_child(mi)
	return root

static func _parts(kind: String) -> Array:
	var out: Array = []
	var lie := Basis(Vector3.RIGHT, -PI * 0.5)  # a tube's top towards -Z
	match kind:
		"rocket":
			out.append([RedlineKit.tube(0.13, 0.13, 0.7, 14), RedlineKit.at(0, 0, 0, lie), BONE, 0.0, 0.1])
			out.append([RedlineKit.tube(0.13, 0.02, 0.32, 14), RedlineKit.at(0, 0, -0.51, lie), DANGER, 0.0, 0.1])
			out.append([RedlineKit.tube(0.136, 0.136, 0.08, 14), RedlineKit.at(0, 0, -0.22, lie), DARK])
			out.append([RedlineKit.tube(0.115, 0.08, 0.14, 14), RedlineKit.at(0, 0, 0.42, lie), DARK, 0.0, 0.8])
			for k in 4:
				var turn := Basis(Vector3.BACK, PI * (0.25 + 0.5 * k))
				out.append([RedlineKit.box(Vector3(0.2, 0.02, 0.26)), Transform3D(turn, turn * Vector3(0.2, 0, 0.24)), DANGER, 0.0, 0.1])
		"shell":
			out.append([RedlineKit.tube(0.2, 0.2, 0.26, 14), RedlineKit.at(0, 0, -0.05, lie), STEEL, 0.0, 0.7])
			out.append([RedlineKit.tube(0.2, 0.04, 0.26, 14), RedlineKit.at(0, 0, -0.31, lie), DANGER, 0.0, 0.3])
			out.append([RedlineKit.tube(0.07, 0.2, 0.3, 14), RedlineKit.at(0, 0, 0.23, lie), STEEL, 0.0, 0.7])
			for k in 4:
				var turn := Basis(Vector3.BACK, PI * 0.5 * k)
				out.append([RedlineKit.box(Vector3(0.14, 0.02, 0.18)), Transform3D(turn, turn * Vector3(0.11, 0, 0.4)), DARK])
		"mine":
			out.append([RedlineKit.tube(0.5, 0.36, 0.14, 18), RedlineKit.at(0, 0.0, 0), DARK, 0.0, 0.5])
			out.append([RedlineKit.tube(0.36, 0.3, 0.07, 18), RedlineKit.at(0, 0.1, 0), STEEL, 0.0, 0.7])
			out.append([RedlineKit.tube(0.1, 0.07, 0.07, 12), RedlineKit.at(0, 0.16, 0), HOT, 3.0])
			for k in 8:
				var turn := Basis(Vector3.UP, TAU * k / 8.0)
				out.append([RedlineKit.tube(0.05, 0.005, 0.16, 6), Transform3D(turn * Basis(Vector3.BACK, -PI * 0.36), turn * Vector3(0.46, 0.08, 0)), STEEL, 0.0, 0.8])
				if k % 2 == 0:
					out.append([RedlineKit.box(Vector3(0.12, 0.02, 0.05)), Transform3D(turn, turn * Vector3(0.33, 0.115, 0)), HOT, 2.0])
		"flare":
			out.append([RedlineKit.tube(0.09, 0.09, 0.42, 12), RedlineKit.at(0, 0.2, 0), Color(0.75, 0.06, 0.1, 0.5)])
			out.append([RedlineKit.tube(0.1, 0.1, 0.07, 12), RedlineKit.at(0, 0.42, 0), STEEL, 0.0, 0.8])
			out.append([RedlineKit.tube(0.05, 0.02, 0.22, 10), RedlineKit.at(0, 0.56, 0), Color(1.0, 0.7, 0.85), 4.0])
			for k in 3:
				var turn := Basis(Vector3.UP, TAU * k / 3.0)
				out.append([RedlineKit.box(Vector3(0.3, 0.03, 0.05)), Transform3D(turn * Basis(Vector3.BACK, 0.3), turn * Vector3(0.18, -0.02, 0)), DARK, 0.0, 0.6])
		"tick":
			for x: float in [-0.17, 0.0, 0.17]:
				out.append([RedlineKit.tube(0.085, 0.085, 0.56, 12), RedlineKit.at(x, 0, 0, lie), DANGER])
				for z: float in [-0.28, 0.28]:
					out.append([RedlineKit.tube(0.088, 0.088, 0.04, 12), RedlineKit.at(x, 0, z, lie), DARK, 0.0, 0.6])
			for z: float in [-0.15, 0.15]:
				out.append([RedlineKit.box(Vector3(0.56, 0.19, 0.05)), RedlineKit.at(0, 0, z), DARK])
			out.append([RedlineKit.box(Vector3(0.26, 0.1, 0.2)), RedlineKit.at(0, 0.13, 0), STEEL, 0.0, 0.6])
			out.append([RedlineKit.box(Vector3(0.2, 0.02, 0.1)), RedlineKit.at(0, 0.185, 0.02), Color(1.0, 0.08, 0.04), 3.0])
			out.append([RedlineKit.tube(0.012, 0.012, 0.2, 6), RedlineKit.at(0.09, 0.27, -0.06), STEEL, 0.0, 0.8])
			out.append([RedlineKit.tube(0.035, 0.035, 0.06, 8), RedlineKit.at(0.09, 0.39, -0.06), Color(1.0, 0.15, 0.05), 4.0])
	return out
