class_name Turret
extends Node3D
## Roof-mounted gun on every car (presentation only: no collision, the hitbox is the kart's ball).
## Yaws toward where it last fired (or the local player's lock target), kicks back on each round with
## a muzzle flash and an ejected casing, and dips its barrel while reloading. Driven by Juice from the
## replicated fired/shot events, so every peer sees the same gun.

const IMPACT_MISS := CombatSystem.SHOT_MISS
const IMPACT_WALL := CombatSystem.SHOT_WALL
const IMPACT_KART := CombatSystem.SHOT_KART
const BARREL_LEN := 0.75  ## m
const RECOIL_KICK := 0.14  ## m the barrel slides back per round
const RECOIL_RETURN := 1.4  ## m/s it returns
const FLASH_TIME := 0.05  ## s
const AIM_HOLD := 1.2  ## s the turret keeps pointing at its last shot before facing forward again
const YAW_RATE := 9.0  ## how fast it swings (exp. smoothing per s)
const RELOAD_PITCH := 0.45  ## rad the barrel dips while reloading
const GUNMETAL := Color(0.16, 0.17, 0.19)

var recoil: float = 0.0  ## current kick (m)
var reloading: bool = false
var last_target: Vector3 = Vector3.ZERO
var aim_point: Variant = null  ## world point to track (local player's lock), or null
var _since_shot: float = 99.0
var _flash_left: float = 0.0
var _yaw: Node3D
var _pitch: Node3D
var _barrel: Node3D
var _flash: MeshInstance3D
var _light: OmniLight3D
var _casings: CPUParticles3D

func _ready() -> void:
	name = "Turret"
	var metal := StandardMaterial3D.new()
	metal.albedo_color = GUNMETAL
	metal.metallic = 0.85
	metal.roughness = 0.35
	var base := MeshInstance3D.new()
	base.mesh = _cyl(0.24, 0.27, 0.08, metal)
	add_child(base)
	_yaw = Node3D.new()
	_yaw.name = "Yaw"
	_yaw.position.y = 0.08
	add_child(_yaw)
	var housing := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.3, 0.2, 0.42)
	hb.material = metal
	housing.mesh = hb
	housing.position = Vector3(0, 0.1, 0.02)
	_yaw.add_child(housing)
	var box := MeshInstance3D.new()  # ammo box on the side
	var ab := BoxMesh.new()
	ab.size = Vector3(0.12, 0.14, 0.22)
	var olive := StandardMaterial3D.new()
	olive.albedo_color = Color(0.25, 0.28, 0.18)
	olive.roughness = 0.7
	ab.material = olive
	box.mesh = ab
	box.position = Vector3(0.22, 0.08, 0.05)
	_yaw.add_child(box)
	_pitch = Node3D.new()
	_pitch.position = Vector3(0, 0.12, -0.1)
	_yaw.add_child(_pitch)
	_barrel = Node3D.new()
	_pitch.add_child(_barrel)
	var barrel := MeshInstance3D.new()
	barrel.mesh = _cyl(0.035, 0.035, BARREL_LEN, metal)
	barrel.rotation.x = PI * 0.5
	barrel.position.z = -BARREL_LEN * 0.5
	_barrel.add_child(barrel)
	var brake := MeshInstance3D.new()
	brake.mesh = _cyl(0.055, 0.055, 0.1, metal)
	brake.rotation.x = PI * 0.5
	brake.position.z = -BARREL_LEN
	_barrel.add_child(brake)
	_flash = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.45, 0.45)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.albedo_color = Color(1.0, 0.75, 0.3)
	fm.albedo_texture = _star()
	q.material = fm
	_flash.mesh = q
	_flash.position.z = -BARREL_LEN - 0.15
	_flash.visible = false
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_barrel.add_child(_flash)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.7, 0.35)
	_light.light_energy = 2.5
	_light.omni_range = 5.0
	_light.position = _flash.position
	_light.visible = false
	_barrel.add_child(_light)
	_casings = CPUParticles3D.new()
	_casings.name = "Casings"
	_casings.emitting = false
	_casings.one_shot = true
	_casings.amount = 1
	_casings.lifetime = 0.6
	_casings.explosiveness = 1.0
	_casings.local_coords = false
	_casings.direction = Vector3(1, 1, 0)
	_casings.spread = 20.0
	_casings.initial_velocity_min = 2.0
	_casings.initial_velocity_max = 3.0
	_casings.gravity = Vector3(0, -9.8, 0)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.012
	cm.bottom_radius = 0.012
	cm.height = 0.05
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.85, 0.65, 0.25)
	brass.metallic = 0.9
	brass.roughness = 0.3
	cm.material = brass
	_casings.mesh = cm
	_casings.position = Vector3(0.16, 0.12, 0.0)
	_yaw.add_child(_casings)
	for n in find_children("*", "GeometryInstance3D", true, false):
		if n != _casings:
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## A round left the barrel toward `target` (world).
func fire(target: Vector3) -> void:
	recoil = RECOIL_KICK
	_flash_left = FLASH_TIME
	_flash.visible = true
	_flash.rotation.z = randf() * TAU
	_light.visible = true
	last_target = target
	_since_shot = 0.0
	_casings.restart()

func flash_visible() -> bool:
	return _flash.visible

func yaw_node() -> Node3D:
	return _yaw

## World position of the muzzle (tracers start here).
func muzzle_position() -> Vector3:
	return _barrel.to_global(Vector3(0, 0, -BARREL_LEN))

func _process(delta: float) -> void:
	recoil = maxf(0.0, recoil - RECOIL_RETURN * delta)
	_barrel.position.z = recoil
	_since_shot += delta
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_flash.visible = false
			_light.visible = false
	var want_world: Variant = null
	if _since_shot < AIM_HOLD:
		want_world = last_target
	elif aim_point != null:
		want_world = aim_point
	var target_yaw := 0.0
	if want_world != null:
		var local := to_local(want_world as Vector3)
		if Vector2(local.x, local.z).length() > 0.5:
			target_yaw = atan2(-local.x, -local.z)
	_yaw.rotation.y = lerp_angle(_yaw.rotation.y, target_yaw, minf(1.0, YAW_RATE * delta))
	_pitch.rotation.x = lerpf(_pitch.rotation.x, -RELOAD_PITCH if reloading else 0.0, minf(1.0, 8.0 * delta))

static func _cyl(r_top: float, r_bot: float, h: float, mat: Material) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = 12
	c.material = mat
	return c

## A soft four-point flash sprite, made once.
static var _star_tex: Texture2D
static func _star() -> Texture2D:
	if _star_tex == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var p := Vector2(x - 31.5, y - 31.5) / 32.0
				var core := maxf(0.0, 1.0 - p.length() * 2.2)
				var rays := maxf(0.0, 1.0 - absf(p.x) * 10.0) * maxf(0.0, 1.0 - absf(p.y)) + maxf(0.0, 1.0 - absf(p.y) * 10.0) * maxf(0.0, 1.0 - absf(p.x))
				var a := clampf(core + rays * 0.8, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_star_tex = ImageTexture.create_from_image(img)
	return _star_tex
