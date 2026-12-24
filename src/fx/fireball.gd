class_name Fireball
extends RefCounted
## Blasts (2.8): a rolling ball of fire and smoke in one draw, a scorched patch, and for fuel drums a
## barrel thrown into the air. Presentation only; every peer makes its own.

const PUFFS := 14
const LIFE := 1.7  ## s
const SCORCH_LIFE := 14.0  ## s
const SCORCH_FADE := 3.0
const SCORCH_LIFT := 0.035  ## m
const THROW_LIFE := 1.9  ## s
const GRAVITY := 16.0  ## m/s2, a little heavier than real: it should come down again soon

static var _mesh: ArrayMesh
static var _mat: ShaderMaterial
static var _barrel: ArrayMesh

## `reach`: about how far the fire goes (m); `smoke` 0..1 how black it ends.
static func burst(parent: Node3D, at: Vector3, reach: float, smoke: float = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Fireball"
	mi.mesh = mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-2, -1, -2) * reach, Vector3(4, 5, 4) * reach)
	mi.set_instance_shader_parameter(&"reach", reach)
	mi.set_instance_shader_parameter(&"smoke", smoke)
	mi.set_instance_shader_parameter(&"age", 0.0)
	parent.add_child(mi)
	mi.global_position = at
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void: mi.set_instance_shader_parameter(&"age", t), 0.0, 1.0, LIFE)
	tw.tween_callback(mi.queue_free)
	return mi

static func scorch(parent: Node3D, at: Vector3, reach: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Scorch"
	var q := PlaneMesh.new()
	q.size = Vector2.ONE * reach * 2.0
	mi.mesh = q
	var m := FxLooks.own("scorch")
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation.y = at.x * 3.0
	parent.add_child(mi)
	mi.global_position = at + Vector3.UP * SCORCH_LIFT
	var tw := mi.create_tween()
	tw.tween_interval(SCORCH_LIFE)
	tw.tween_property(m, "albedo_color:a", 0.0, SCORCH_FADE)
	tw.tween_callback(mi.queue_free)

## A burnt barrel on its way up, tumbling, and down again.
static func throw_barrel(parent: Node3D, at: Vector3, v: Vector3) -> void:
	if _barrel == null:
		_barrel = CoverKit.burnt_drum()
	var mi := MeshInstance3D.new()
	mi.name = "Barrel"
	mi.mesh = _barrel
	parent.add_child(mi)
	mi.global_position = at
	var axis := v.cross(Vector3.UP).normalized() if absf(v.x) + absf(v.z) > 0.1 else Vector3.RIGHT
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		mi.global_position = at + v * t + Vector3.DOWN * GRAVITY * 0.5 * t * t
		mi.basis = Basis(axis, -t * 9.0), 0.0, THROW_LIFE, THROW_LIFE)
	tw.tween_callback(mi.queue_free)

## The shared mesh with its material: WarmUp draws it before the first blast.
static func mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://src/shaders/fireball.gdshader")
	_mat.set_shader_parameter("noise_tex", RedlineFxArt.noise())
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	for k in PUFFS:
		var way := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.1, 1.0), rng.randf_range(-1, 1)).limit_length(1.0)
		var col := Color(way.x * 0.5 + 0.5, way.y * 0.5 + 0.5, way.z * 0.5 + 0.5, rng.randf())
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			v.append(Vector3(corner.x, corner.y, k * 0.001))
			uv.append(corner)
			c.append(col)
		idx.append_array([k * 4, k * 4 + 1, k * 4 + 2, k * 4, k * 4 + 2, k * 4 + 3])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mesh.surface_set_material(0, _mat)
	return _mesh
