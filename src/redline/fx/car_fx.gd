class_name RedlineCarFx
extends Node3D
## The effects one REDLINE car carries: nitro flames at its real exhaust points with their light on the
## road, tail-light trails, hot brake discs, heat shimmer. A child of the car's visual; the smoke, sparks
## and marks it throws go into RedlineFx's shared rings. Everything is made once and hidden when idle.

const FLAME := preload("res://src/redline/fx/shaders/flame.gdshader")
const GLOW := preload("res://src/redline/fx/shaders/glow.gdshader")
const TRAIL := preload("res://src/redline/fx/shaders/trail.gdshader")
const SHIMMER := preload("res://src/redline/fx/shaders/shimmer.gdshader")
const WHEEL_NAMES: Array[String] = ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]
const BRAKE_NAMES: Array[String] = ["Brake_FL", "Brake_FR", "Brake_RL", "Brake_RR"]
## Used until the car model is there (docs/redline/CONTRACT.md, "Car model"): a 4.4 m car.
const DEFAULT_WHEELS: Array[Vector3] = [Vector3(-0.8, 0, -1.3), Vector3(0.8, 0, -1.3), Vector3(-0.8, 0, 1.3), Vector3(0.8, 0, 1.3)]
const DEFAULT_EXHAUSTS: Array[Vector3] = [Vector3(-0.45, 0.32, 2.15), Vector3(0.45, 0.32, 2.15)]
const DEFAULT_LAMPS := Vector3(0.68, 0.7, 2.1)
const FLAME_LENGTH := 1.55  ## m at full burn
const LEVEL_LENGTH: Array[float] = [1.0, 1.0, 1.1, 1.4, 1.8]  ## of the flame, by strength of nitro
const LEVEL_COLORS: Array[Color] = [Color(0.03, 0.2, 1.0), Color(0.03, 0.2, 1.0), Color(1.0, 0.3, 0.04), Color(0.05, 0.9, 0.35), Color(1.0, 0.04, 0.1)]
const FLAME_WIDTH := 0.46
const LIT_RISE := 9.0  ## /s
const LIT_FALL := 5.0
const POP_POWER := 0.38  ## a backfire's flame
const POP_FALL := 6.0
const ROAD_POOL := Vector2(3.0, 3.8)
const POOL_POWER := 0.28
const POOL_Y := 0.05
const NITRO_COLOR := Color(0.1, 0.42, 1.0)
const LAMP_COLOR := Color(1.0, 0.05, 0.02)
const TRAIL_WIDTH := 0.13
const TRAIL_SEGMENTS := 12
const LOCAL_TRAIL := 0.22  ## your own trails run at the camera: dimmer
const NITRO_LIGHT_ENERGY := 2.0
const NITRO_LIGHT_RANGE := 8.0
const DISC_SIZE := 0.42
const DISC_COLOR := Color(1.0, 0.22, 0.03)
const HOT := 0.12  ## discs glow from here

static var _mats: Dictionary = {}

var id: int = -1
var car: Kart
var drive := RedlineDriveState.new()
var local: bool = false
var wheels: Array[Vector3] = []  ## contact points, car-local
var flames: Array[MeshInstance3D] = []
var pools: MeshInstance3D
var trail: MeshInstance3D
var discs: Array[MeshInstance3D] = []
var shimmer: MeshInstance3D
var light: OmniLight3D
var lights: RedlineOwnLights
var burn: float = 0.0  ## 0..1 nitro flame now
var pop: float = 0.0
var _level: int = 0  ## strength the flame shows
var heat: float = 0.0  ## brake discs, 0..1
var hint: int = -1  ## nearest centreline sample (RedlineFx keeps it)
var smoke_due: float = 0.0
var spray_due: float = 0.0
var last_xform := Transform3D.IDENTITY  ## last tick: what the screen shows now (physics interpolation)
var prev_xform := Transform3D.IDENTITY
var last_mark: Array[Vector3] = [Vector3.INF, Vector3.INF]
var was_grounded: bool = true
var fall_speed: float = 0.0
var scrape_due: float = 0.0
var yaw_rate: float = 0.0
var _last_heading: float = 0.0

func setup(p_id: int, p_car: Kart, p_local: bool) -> void:
	name = "CarFx"
	id = p_id
	car = p_car
	local = p_local
	drive.setup(car)
	var visual := car.visual
	visual.add_child(self)
	_find_wheels(visual)
	var tips := _exhausts(visual)
	for i in tips.size():
		var f := _mesh(RedlineFxArt.flame(FLAME_WIDTH), _material("flame"), "Flame%d" % i)
		f.position = tips[i]
		f.custom_aabb = AABB(Vector3(-0.6, -0.6, -0.4), Vector3(1.2, 1.2, 1.6))
		f.set_instance_shader_parameter(&"seed", float(id * 3 + i) * 1.7)
		flames.append(f)
	pools = _mesh(RedlineFxArt.floor_quad(), _material("glow"), "RoadGlow")
	pools.scale = Vector3(ROAD_POOL.x, 1.0, ROAD_POOL.y)
	var tail_z := tips[0].z if not tips.is_empty() else DEFAULT_LAMPS.z
	pools.position = Vector3(0.0, POOL_Y, tail_z + ROAD_POOL.y * 0.28)
	pools.set_instance_shader_parameter(&"tint", NITRO_COLOR)
	var lamp := _lamp(visual)
	trail = _mesh(RedlineFxArt.trail(lamp.x, TRAIL_WIDTH, TRAIL_SEGMENTS), _material("trail"), "Trails")
	trail.position = Vector3(0.0, lamp.y, lamp.z)
	trail.custom_aabb = AABB(Vector3(-6, -0.5, 0), Vector3(12, 1, 20))
	trail.set_instance_shader_parameter(&"tint", LAMP_COLOR)
	for n in BRAKE_NAMES:
		var hub := visual.find_child(n, true, false) as Node3D
		if hub != null:
			var d := _mesh(RedlineFxArt.floor_quad(), _material("glow"), "Hot")
			remove_child(d)
			hub.add_child(d)
			d.rotation.z = PI * 0.5  # facing sideways, like the disc
			d.scale = Vector3.ONE * DISC_SIZE
			d.set_instance_shader_parameter(&"tint", DISC_COLOR)
			d.set_instance_shader_parameter(&"ring", 1.0)
			discs.append(d)
	if local:
		shimmer = _mesh(QuadMesh.new(), _material("shimmer"), "Shimmer")
		(shimmer.mesh as QuadMesh).size = Vector2(1.5, 0.7)
		shimmer.position = Vector3(0.0, (tips[0].y if not tips.is_empty() else 0.4), tail_z + 1.1)
		lights = RedlineOwnLights.new()
		add_child(lights)
		lights.setup(self, wheels[0].z - 0.8)
		light = OmniLight3D.new()
		light.name = "NitroLight"
		light.light_color = Color(0.35, 0.65, 1.0)
		light.omni_range = NITRO_LIGHT_RANGE
		light.shadow_enabled = false
		light.visible = false
		light.position = Vector3(0.0, 0.7, tail_z + 0.8)
		add_child(light)
	last_xform = visual.global_transform
	prev_xform = last_xform
	_last_heading = car.heading

func _mesh(m: Mesh, mat: Material, n: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi

static func _material(kind: String) -> ShaderMaterial:
	if not _mats.has(kind):
		var m := ShaderMaterial.new()
		m.shader = {"flame": FLAME, "glow": GLOW, "trail": TRAIL, "shimmer": SHIMMER}[kind]
		if kind == "flame" or kind == "shimmer":
			m.set_shader_parameter("noise_tex", RedlineFxArt.noise())
		_mats[kind] = m
	return _mats[kind]

func _local_of(visual: Node3D, n: Node3D) -> Vector3:
	return visual.global_transform.affine_inverse() * n.global_position

func _find_wheels(visual: Node3D) -> void:
	wheels = DEFAULT_WHEELS.duplicate()
	for i in WHEEL_NAMES.size():
		var w := visual.find_child(WHEEL_NAMES[i], true, false) as Node3D
		if w != null:
			var p := _local_of(visual, w)
			wheels[i] = Vector3(p.x, 0.0, p.z)

func _exhausts(visual: Node3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if visual.has_method(&"exhaust_points"):
		for n: Variant in visual.call(&"exhaust_points"):
			if n is Node3D:
				out.append(_local_of(visual, n))
	return out if not out.is_empty() else DEFAULT_EXHAUSTS.duplicate()

func _lamp(visual: Node3D) -> Vector3:
	var n := visual.find_child("Taillight_R", true, false) as Node3D
	if n == null:
		return DEFAULT_LAMPS
	var p := _local_of(visual, n)
	return Vector3(absf(p.x), p.y, p.z)

## The exhaust banged (EngineSound.popped).
func backfire() -> void:
	pop = POP_POWER

## Physics rate: remember where the car was, so what it throws starts where the screen shows it.
func track(delta: float) -> void:
	prev_xform = last_xform
	last_xform = car.visual.global_transform
	var turn := wrapf(car.heading - _last_heading, -PI, PI) / maxf(delta, 0.0001)
	_last_heading = car.heading
	yaw_rate = (car as RedlineCar).yaw_rate if car is RedlineCar else lerpf(yaw_rate, turn, 0.25)

## A wheel's contact point, `t` of the way through the last tick.
func wheel_at(i: int, t: float) -> Vector3:
	return prev_xform.interpolate_with(last_xform, t) * wheels[i]

## Every frame: what the car wears.
func dress(delta: float, near: bool, b: RedlineFxBudget, t: RedlineShowTuning) -> void:
	var shown := near and not car.disabled
	var want := 1.0 if drive.nitro_active and shown else 0.0
	burn = move_toward(burn, want, (LIT_RISE if want > burn else LIT_FALL) * delta)
	pop = move_toward(pop, 0.0, POP_FALL * delta)
	if drive.burn_level > 0:
		_level = drive.burn_level
	elif burn <= 0.01:
		_level = 0
	var power := maxf(burn, pop)
	var lit := power > 0.01 and shown
	for f in flames:
		f.visible = lit
		if lit:
			f.scale.z = FLAME_LENGTH * LEVEL_LENGTH[_level]
			f.set_instance_shader_parameter(&"power", power)
			f.set_instance_shader_parameter(&"tint", LEVEL_COLORS[_level])
			f.set_instance_shader_parameter(&"fire", 0.0 if burn >= pop else 1.0)
	pools.visible = burn > 0.01 and shown and drive.grounded
	if pools.visible:
		pools.set_instance_shader_parameter(&"power", burn * POOL_POWER)
	if light != null:
		light.visible = b.nitro_light and burn > 0.01
		light.light_energy = burn * NITRO_LIGHT_ENERGY
		light.light_color = LEVEL_COLORS[_level].lerp(Color.WHITE, 0.15)
		shimmer.visible = b.shimmer and burn > 0.05
		if shimmer.visible:
			shimmer.set_instance_shader_parameter(&"power", burn)
	_dress_trail(shown and b.trails, t)
	heat = clampf(heat + (drive.braking * clampf(drive.speed / 45.0, 0.0, 1.0) * t.disc_heat_up - t.disc_cool * (0.3 + heat)) * delta, 0.0, 1.0)
	var glowing := heat > HOT and shown and b.disc_glow
	for d in discs:
		d.visible = glowing
		if glowing:
			d.set_instance_shader_parameter(&"power", (heat - HOT) * 2.2)

func _dress_trail(allowed: bool, t: RedlineShowTuning) -> void:
	var f := clampf(inverse_lerp(t.trail_from_kmh, t.trail_full_kmh, drive.kmh), 0.0, 1.0)
	trail.visible = allowed and f > 0.02
	if not trail.visible:
		return
	trail.set_instance_shader_parameter(&"reach", t.trail_length * f)
	trail.set_instance_shader_parameter(&"glow", f * (LOCAL_TRAIL if local else 1.0))
	# Travelling the circle of radius v / yaw rate: behind the car the path curves towards the inside.
	trail.set_instance_shader_parameter(&"bend", clampf(-yaw_rate / maxf(drive.speed, 5.0), -0.03, 0.03))
