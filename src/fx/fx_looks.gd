class_name FxLooks
extends RefCounted
## Materials of effects that come and go in a fight (2.2.3). They used to be made anew each time; with the last
## one gone the engine threw its shader away and built it again at the next shot, a jerk every time. Here each
## is made once and kept, and WarmUp draws them all while the match opens.

const KINDS: PackedStringArray = ["tracer", "ring", "fire", "charred", "tyre_smoke", "dust", "token", "beam", "telegraph", "scorch"]

static var _made: Dictionary = {}
static var _shield: ShaderMaterial

## The shared material of a kind; `color` tells apart those that come in colours.
static func material(kind: String, color: Color = Color.WHITE) -> StandardMaterial3D:
	var key := [kind, color]
	if not _made.has(key):
		_made[key] = _make(kind, color)
	return _made[key]

## One to change over its life (a fading ring). The shared one stays, and with it the shader.
static func own(kind: String, color: Color = Color.WHITE) -> StandardMaterial3D:
	return material(kind, color).duplicate() as StandardMaterial3D

static func shield() -> ShaderMaterial:
	if _shield == null:
		_shield = ShaderMaterial.new()
		_shield.shader = load("res://src/shaders/shield.gdshader")
	return _shield

## Something small of every kind.
static func samples() -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	for kind in KINDS:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.material = material(kind)
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	var bubble := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.material = shield()
	bubble.mesh = ball
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.append(bubble)
	var ball_of_fire := MeshInstance3D.new()
	ball_of_fire.mesh = Fireball.mesh()
	ball_of_fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.append(ball_of_fire)
	return out

static func _make(kind: String, color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	match kind:
		"charred":
			m.roughness = 0.95
			return m
		"token":
			m.albedo_color = color.darkened(0.75)
			m.metallic_specular = 0.2
			m.emission_enabled = true
			m.emission = Color(color.r * 0.3, color.g * 0.6, color.b * 0.6)  # deep: ACES turns the brightest lights white
			m.emission_energy_multiplier = Bloom.values().token
			return m
		"telegraph":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			return m
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	match kind:
		"tracer":
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		"fire":
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.vertex_color_use_as_albedo = true
			m.albedo_texture = HarborLife._puff_texture()
		"scorch":
			m.albedo_texture = HarborLife._puff_texture()
			m.albedo_color = Color(0.012, 0.01, 0.008, 0.85)
		"tyre_smoke":
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			m.albedo_texture = HarborLife._puff_texture()
		"dust":
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			m.vertex_color_use_as_albedo = true
			m.albedo_texture = HarborLife._puff_texture()
		"beam":
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
