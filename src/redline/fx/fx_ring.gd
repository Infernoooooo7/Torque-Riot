class_name RedlineFxRing
extends MultiMeshInstance3D
## A fixed-size ring of particles in one draw call: smoke, sparks, spray, confetti. A particle is written
## once, when it is born; the shader moves it from its age (fx/shaders/*.gdshader). Never grows: when it
## is full the oldest is reused. No allocation per particle, nothing to update per frame but the clock.

const FAR := AABB(Vector3(-20000, -5000, -20000), Vector3(40000, 10000, 40000))  ## never culled as a whole

var clock: float = 0.0
var emitted: int = 0
var _next: int = 0
var _alive_until: float = 0.0
var _mat: ShaderMaterial
var _rng := RandomNumberGenerator.new()

func setup(node_name: String, capacity: int, shader: Shader, params: Dictionary = {}) -> void:
	name = node_name
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # the transforms are data
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	for k: String in params:
		_mat.set_shader_parameter(k, params[k])
	var q := QuadMesh.new()
	q.material = _mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = q
	mm.custom_aabb = FAR
	mm.instance_count = maxi(1, capacity)
	mm.visible_instance_count = 0
	multimesh = mm
	visible = false
	_rng.seed = hash(node_name)

func capacity() -> int:
	return multimesh.instance_count

## `sizes`: first and last size (sparks: width and streak time). `up`: height of `at` above the road.
func emit(at: Vector3, vel: Vector3, life: float, sizes: Vector2, gravity: float, drag: float, color: Color, up: float = 0.0) -> void:
	var mm := multimesh
	mm.set_instance_transform(_next, Transform3D(vel, Vector3(clock, life, drag), Vector3(sizes.x, sizes.y, gravity), at))
	mm.set_instance_color(_next, color)
	mm.set_instance_custom_data(_next, Color(_rng.randf(), up if up > 0.0 else _rng.randf_range(-0.6, 0.6), 0.0, 0.0))
	emitted += 1
	_next = (_next + 1) % mm.instance_count
	if mm.visible_instance_count < mm.instance_count:
		mm.visible_instance_count = mini(emitted, mm.instance_count)
	_alive_until = maxf(_alive_until, clock + life)
	visible = true

func tick(delta: float) -> void:
	if not visible:
		return
	clock += delta
	_mat.set_shader_parameter(&"clock", clock)
	if clock > _alive_until:
		visible = false  # nothing left to draw
		multimesh.visible_instance_count = 0
		emitted = 0
		_next = 0
		clock = 0.0
		_alive_until = 0.0
