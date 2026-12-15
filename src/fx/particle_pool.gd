class_name ParticlePool
extends Node3D
## Fixed-size pool of one-shot bursts (sparks, debris, smoke). Never grows: the oldest is reused.

var size: int = 24
var _pool: Array[CPUParticles3D] = []
var _next: int = 0

func _init(p_size: int = 24) -> void:
	size = p_size

func _ready() -> void:
	for i in size:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.emitting = false
		p.amount = BASE_AMOUNT
		p.lifetime = 0.45  # fast-decaying (SPEC §7)
		p.explosiveness = 0.95
		p.direction = Vector3.UP
		p.spread = 70.0
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 9.0
		p.gravity = Vector3(0, -14, 0)
		p.scale_amount_min = SCALE_MIN
		p.scale_amount_max = SCALE_MAX
		p.particle_flag_align_y = true  # 1.0.5: streaks along their flight, not round blobs
		p.scale_amount_curve = _shrink()
		var m := BoxMesh.new()  # a thin rod: 12 triangles, stretched along its velocity
		m.size = Vector3(STREAK_W, 1.0, STREAK_W)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.6, 0.2)
		mat.vertex_color_use_as_albedo = true
		m.material = mat
		p.mesh = m
		add_child(p)
		_pool.append(p)

const BASE_AMOUNT := 24
const SCALE_MIN := 0.05  ## m, streak length (1.0.5: was 0.06-0.14 m round blobs)
const SCALE_MAX := 0.1
const STREAK_W := 0.22  ## streak thickness as a share of its length

## Sparks burn out: full size, then shrinking to nothing by the end of their short life.
static var _curve: Curve
static func _shrink() -> Curve:
	if _curve == null:
		_curve = Curve.new()
		_curve.add_point(Vector2(0.0, 1.0))
		_curve.add_point(Vector2(0.6, 0.8))
		_curve.add_point(Vector2(1.0, 0.0))
	return _curve

func burst(at: Vector3, color: Color) -> void:
	if _pool.is_empty():
		return
	var p := _pool[_next]
	p.amount = maxi(4, int(BASE_AMOUNT * GraphicsSettings.current.particle_scale))  # preset budget
	_next = (_next + 1) % _pool.size()
	p.global_position = at
	p.color = color
	p.restart()

func count() -> int:
	return _pool.size()
