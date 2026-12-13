class_name CameraFx
extends Node3D
## Lens-space effects attached to the chase camera (presentation only, SPEC §8.2 presets):
## rain streaks in front of the lens while it rains (`camera_rain`) and speed lines while boosting
## or near top speed (`speed_lines`).

const SPEED_LINE_RATIO := 0.92  ## fraction of max speed that counts as "fast"
const RAIN_AMOUNT := 60
const LINE_AMOUNT := 24

var kart: Kart
var arena: GreyboxArena
var rain: CPUParticles3D
var lines: CPUParticles3D
var _preset: GraphicsPreset

func setup(p_kart: Kart, p_arena: GreyboxArena) -> void:
	kart = p_kart
	arena = p_arena
	rain = _streaks(RAIN_AMOUNT, Color(0.75, 0.85, 1.0, 0.35), Vector3(0.012, 0.35, 0.012))
	rain.emission_box_extents = Vector3(2.5, 1.6, 0.5)
	rain.position = Vector3(0, 0.6, -2.0)
	rain.direction = Vector3(0, -1, 0.2)
	rain.initial_velocity_min = 9.0
	rain.initial_velocity_max = 12.0
	rain.lifetime = 0.25
	lines = _streaks(LINE_AMOUNT, Color(1, 1, 1, 0.28), Vector3(0.01, 0.01, 1.2))
	lines.emission_box_extents = Vector3(3.0, 1.8, 0.5)
	lines.position = Vector3(0, 0, -7.0)
	lines.direction = Vector3(0, 0, 1)
	lines.spread = 0.0
	lines.initial_velocity_min = 30.0
	lines.initial_velocity_max = 40.0
	lines.lifetime = 0.22
	GraphicsSettings.changed.connect(func(p: GraphicsPreset) -> void: _preset = p)
	_preset = GraphicsSettings.current

func _streaks(amount: int, color: Color, size: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.local_coords = true
	p.amount = amount
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.gravity = Vector3.ZERO
	var m := BoxMesh.new()
	m.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.disable_receive_shadows = true
	m.material = mat
	p.mesh = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p

## Which effects should run right now (pure, tested).
func wanted() -> Dictionary:
	var p := _preset
	var raining := arena != null and arena.is_raining()
	var fast := kart != null and (kart.is_boosting() or kart.get_speed() > kart.tuning.max_speed * SPEED_LINE_RATIO)
	return {"rain": p != null and p.camera_rain and raining, "lines": p != null and p.speed_lines and fast}

func _process(_delta: float) -> void:
	if kart == null or not is_instance_valid(kart):
		return
	var w := wanted()
	rain.emitting = w["rain"]
	lines.emitting = w["lines"]
