class_name Fireworks
extends Node3D
## 1.0.17: a fireworks show over the start gantry when the winner crosses the line. Each rocket is a
## one-shot burst of glowing sparks (CPU particles, unshaded) with a boom; presentation only.

const SHOW := 8  ## bursts per show
const GAP := 0.3  ## s between bursts
const SPREAD := Vector3(12.0, 5.0, 8.0)  ## m: bursts scatter this far around the centre
const RISE := 16.0  ## m above the gantry
const SPARKS := 90
const SPARK_SPEED := 17.0
const SPARK_LIFE := 2.0
const SPARK_SIZE := 0.45
const COLORS: Array[Color] = [Color(1.0, 0.35, 0.2), Color(0.3, 0.8, 1.0), Color(1.0, 0.85, 0.3),
	Color(0.6, 1.0, 0.4), Color(1.0, 0.4, 0.85)]
const BOOM_DB := 4.0

var bursts: int = 0
var _left: int = 0
var _next: float = 0.0
var _rng := RandomNumberGenerator.new()
static var _spark_mesh: QuadMesh

func launch() -> void:
	_rng.seed = bursts + 1
	_left = SHOW
	_next = 0.0

func _process(delta: float) -> void:
	if _left <= 0:
		return
	_next -= delta
	if _next > 0.0:
		return
	_next = GAP
	_left -= 1
	var at := global_position + Vector3.UP * RISE + Vector3(_rng.randf_range(-SPREAD.x, SPREAD.x),
		_rng.randf_range(-SPREAD.y, SPREAD.y), _rng.randf_range(-SPREAD.z, SPREAD.z))
	_burst(at, COLORS[_rng.randi() % COLORS.size()])

func _burst(at: Vector3, c: Color) -> void:
	bursts += 1
	var p := CPUParticles3D.new()
	p.name = "Burst%d" % bursts
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = SPARKS
	p.lifetime = SPARK_LIFE
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.3
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = SPARK_SPEED * 0.6
	p.initial_velocity_max = SPARK_SPEED
	p.gravity = Vector3(0, -2.5, 0)
	p.damping_min = 5.0
	p.damping_max = 7.0  # sparks fly out fast, then hang and drift down
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	p.color = c
	p.mesh = _spark()
	add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)
	Audio.play_at("firework", at, BOOM_DB)

static func _spark() -> QuadMesh:
	if _spark_mesh == null:
		_spark_mesh = QuadMesh.new()
		_spark_mesh.size = Vector2.ONE * SPARK_SIZE
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var dot := GradientTexture2D.new()  # a round glow, not a square
		dot.fill = GradientTexture2D.FILL_RADIAL
		dot.fill_from = Vector2(0.5, 0.5)
		dot.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		dot.gradient = g
		m.albedo_texture = dot
		_spark_mesh.material = m
	return _spark_mesh
