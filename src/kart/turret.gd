class_name Turret
extends Node3D
## Roof-mounted gun on every car (presentation only: no collision, the hitbox is the kart's ball).
## Yaws toward where it last fired (or the local player's lock target), kicks back on each round with
## a muzzle flash and an ejected casing, and dips its barrel while reloading. Driven by Juice from the
## replicated fired/shot events, so every peer sees the same gun.
## 0.14.3 (realism stage 4): it carries the gun the car holds (GunLook, data/guns/): scanned pistol and
## rifle, a built shotgun and launcher, each with its own kick, muzzle climb, flash and light.

const IMPACT_MISS := CombatSystem.SHOT_MISS
const IMPACT_WALL := CombatSystem.SHOT_WALL
const IMPACT_KART := CombatSystem.SHOT_KART
const FLASH_TIME := 0.05  ## s
const PITCH_RATE := 18.0  ## how fast the barrel follows climb / reload dip (exp. smoothing per s)
const CLIMB_HOLD := 0.15  ## s after the last round before the muzzle starts to settle
const AMMO_BOX := "res://assets/models/ammo_box/ammo_box_prop.res"
const WOOD := Color(0.32, 0.19, 0.1)
const OLIVE := Color(0.22, 0.25, 0.16)
const MOUNT_DARK := Color(0.08, 0.085, 0.09)
const AIM_HOLD := 1.2  ## s the turret keeps pointing at its last shot before facing forward again
const YAW_RATE := 9.0  ## how fast it swings (exp. smoothing per s)
const RELOAD_PITCH := 0.45  ## rad the barrel dips while reloading
const GUNMETAL := Color(0.16, 0.17, 0.19)

var recoil: float = 0.0  ## current kick (m)
var climb: float = 0.0  ## current muzzle climb (rad), from sustained fire
var gun_id: StringName = &""
var look: GunLook
var _gun: Node3D
var _metal: StandardMaterial3D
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
var _mount: MeshInstance3D
var _ammo: MeshInstance3D

func _ready() -> void:
	name = "Turret"
	_metal = metal_material()
	_yaw = Node3D.new()
	_yaw.name = "Yaw"
	_yaw.position.y = 0.08
	add_child(_yaw)
	_mount = MeshInstance3D.new()  # base ring + mount: one shared mesh, two draws (1.0.7)
	_mount.name = "Mount"
	_mount.mesh = mount_mesh()
	_yaw.add_child(_mount)
	_ammo = MeshInstance3D.new()  # ammo can on the side (CC0 scan, 0.14.3)
	_ammo.name = "AmmoBox"
	_ammo.mesh = load(AMMO_BOX)
	_ammo.scale = Vector3.ONE * 1.1
	_ammo.position = Vector3(0.23, 0.0, 0.05)
	_yaw.add_child(_ammo)
	_pitch = Node3D.new()
	_pitch.position = Vector3(0, 0.12, -0.1)
	_yaw.add_child(_pitch)
	_barrel = Node3D.new()
	_pitch.add_child(_barrel)
	_flash = MeshInstance3D.new()
	_flash.name = "Flash"
	var q := QuadMesh.new()
	q.size = Vector2(0.45, 0.45)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA  # the star's alpha shapes the flash (else a square)
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.albedo_color = Color(1.0, 0.75, 0.3)
	fm.albedo_texture = _star()
	q.material = fm
	_flash.mesh = q

	_flash.visible = false
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_barrel.add_child(_flash)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.7, 0.35)
	_light.light_energy = 2.5
	_light.omni_range = 5.0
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
	set_gun(CombatSystem.SIDEARM_ID)
	_no_shadows()
	if _far_distance > 0.0:
		set_far_lod(_far_distance)

func _no_shadows() -> void:
	for n in find_children("*", "GeometryInstance3D", true, false):
		if n != _casings:
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## 1.0: a proper weapon mount instead of a plain box: the roof ring, a turntable, two cradle plates
## holding the gun on a trunnion at the pitch pivot, a sloped front shield and an electronics box.
## 1.0.7: merged into ONE mesh shared by every turret (gunmetal + dark surfaces: 2 draws, was 8). It
## turns with the yaw; the roof ring is round, so turning it changes nothing you can see.
static var _mount_mesh: ArrayMesh
static var _metal_mat: StandardMaterial3D
static var _dark_mat: StandardMaterial3D

static func metal_material() -> StandardMaterial3D:
	if _metal_mat == null:
		_metal_mat = StandardMaterial3D.new()
		_metal_mat.resource_name = "gunmetal"
		_metal_mat.albedo_color = GUNMETAL
		_metal_mat.metallic = 0.85
		_metal_mat.roughness = 0.35
	return _metal_mat

static func mount_mesh() -> ArrayMesh:
	if _mount_mesh != null:
		return _mount_mesh
	if _dark_mat == null:
		_dark_mat = StandardMaterial3D.new()
		_dark_mat.resource_name = "mount_dark"
		_dark_mat.albedo_color = MOUNT_DARK
		_dark_mat.metallic = 0.6
		_dark_mat.roughness = 0.5
	var parts := [  # [mesh, position (yaw space), rotation (deg), dark?]
		[_cyl(0.24, 0.27, 0.08, null), Vector3(0, -0.04, 0), Vector3.ZERO, false],  # roof ring
		[_cyl(0.2, 0.22, 0.05, null), Vector3(0, 0.025, 0), Vector3.ZERO, true],  # turntable
		[_box(Vector3(0.24, 0.07, 0.3), null), Vector3(0, 0.085, 0.02), Vector3.ZERO, false],  # deck
		[_box(Vector3(0.025, 0.17, 0.26), null), Vector3(-0.115, 0.17, -0.04), Vector3.ZERO, false],  # cradle plates
		[_box(Vector3(0.025, 0.17, 0.26), null), Vector3(0.115, 0.17, -0.04), Vector3.ZERO, false],
		[_cyl(0.035, 0.035, 0.26, null), Vector3(0, 0.2, -0.1), Vector3(0, 0, 90), true],  # trunnion (pitch axis)
		[_box(Vector3(0.24, 0.12, 0.025), null), Vector3(0, 0.12, -0.17), Vector3(-28, 0, 0), false],  # front shield
		[_box(Vector3(0.18, 0.09, 0.1), null), Vector3(0, 0.165, 0.13), Vector3.ZERO, true],  # electronics box
	]
	var metal := MeshJoin.new()
	var dark := MeshJoin.new()
	for p: Array in parts:
		var xf := Transform3D(Basis.from_euler((p[2] as Vector3) * PI / 180.0), p[1])
		(dark if p[3] else metal).add(p[0], xf)
	_mount_mesh = dark.commit(metal.commit(null, metal_material()), _dark_mat)
	return _mount_mesh

## Mount the gun the car holds (weapon id; anything without a look shows the turret pistol).
func set_gun(weapon: StringName) -> void:
	var l := GunLook.for_weapon(weapon)
	if l == look and _gun != null:
		return
	look = l
	gun_id = l.id
	if _gun != null:
		_gun.visibility_parent = NodePath()  # it lingers until freed: let go of the far mesh now
		_gun.queue_free()
	_gun = Node3D.new()
	_gun.name = "Gun"
	_barrel.add_child(_gun)
	if l.model != "":
		var mi := MeshInstance3D.new()
		mi.mesh = load(l.model)
		mi.scale = Vector3.ONE * l.model_scale
		mi.rotation_degrees = l.model_rot_deg
		mi.position = l.model_offset
		_gun.add_child(mi)
	_build_parts(l)
	_flash.position = l.muzzle + Vector3(0, 0, -0.12 * l.flash_size)
	(_flash.mesh as QuadMesh).size = Vector2.ONE * l.flash_size
	_light.position = l.muzzle
	_light.omni_range = l.flash_range
	_light.light_color = l.flash_color
	if _far != null:  # a new node, not a new mesh on the old one: its parts may not be in the renderer yet
		var d := _far_distance
		for n: Node3D in [_mount, _ammo, _casings]:
			n.visibility_parent = NodePath()  # unlink before the old far leaves (relinked below)
		_yaw.remove_child(_far)  # out now, so the new one is "Far" again (queue_free leaves the name taken)
		_far.queue_free()
		_far = null
		set_far_lod(d)
	if is_inside_tree():
		_no_shadows()

# ---------------------------------------------------------------- 1.0.27: far level of detail

var _far: MeshInstance3D
var _far_distance: float = 0.0
static var _far_meshes: Dictionary = {}  ## GunLook id -> ArrayMesh

## The whole turret as one mesh far away (null until a car turns its far LOD on).
func far_node() -> MeshInstance3D:
	return _far

## Past `distance` the turret is one mesh (mount, ammo can and gun at rest, one shared material: 1
## draw, was ~5) that still turns with the yaw; the detailed parts hang off it like the car's do
## (CarLod). 0 = always the detailed turret (your own car, the Garage, LOD off). The muzzle flash and
## its light stay out of it: a shot is worth seeing from anywhere.
func set_far_lod(distance: float) -> void:
	_far_distance = distance
	if _yaw == null:
		return  # _ready applies it
	if distance <= 0.0:
		if _far != null:
			_far.visible = false  # a hidden parent drops out: the detailed parts always show
		return
	if _far == null:
		_far = MeshInstance3D.new()
		_far.name = "Far"
		_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_far.visibility_range_begin_margin = CarLod.HYSTERESIS
		_far.mesh = far_mesh()
		_yaw.add_child(_far)
		_link_far()
	_far.visible = true
	_far.visibility_range_begin = distance

func _link_far() -> void:
	for n: Node3D in [_mount, _ammo, _gun, _casings]:
		n.visibility_parent = n.get_path_to(_far)

const BAKED := "res://assets/models/guns/far/%s.res"  ## by tools/models/bake_far.gd

static func baked_path(id: StringName) -> String:
	return BAKED % id

## Shared per gun look, baked (2.13.1).
func far_mesh() -> ArrayMesh:
	if not _far_meshes.has(look.id):
		_far_meshes[look.id] = CarLod.dressed(load(baked_path(look.id)) as ArrayMesh)
	return _far_meshes[look.id]

## The bake: from this turret's parts at rest (no climb, no recoil). The scanned ammo
## can becomes a box in its own colour (a few pixels far away, a thousand triangles up close).
func build_far() -> ArrayMesh:
	var b := CarLod.Builder.new()
	for s in _mount.mesh.get_surface_count():
		b.add(_mount.mesh, s, _mount.transform, _mount.get_active_material(s))
	_add_bounds(b, _ammo, _ammo.transform)
	var rest := Transform3D(Basis.IDENTITY, _pitch.position)  # barrel at rest
	for mi: MeshInstance3D in _gun.find_children("*", "MeshInstance3D", true, false):
		var xf := rest * CarLod.relative_transform(mi, _barrel)
		for s in mi.mesh.get_surface_count():  # the gun keeps its shape (a box reads as a shield)
			b.add(mi.mesh, s, xf, mi.get_active_material(s))
	var m := b.commit()
	m.resource_name = "turret_far_%s" % look.id
	return m

static func _add_bounds(b: CarLod.Builder, mi: MeshInstance3D, xf: Transform3D) -> void:
	for s in mi.mesh.get_surface_count():
		var v: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		if v.is_empty():
			continue
		var box := AABB(v[0], Vector3.ZERO)
		for p in v:
			box = box.expand(p)
		b.add_box(box, xf, mi.get_active_material(s))

## Parts built here: a box magazine under the rifle, a pump shotgun, a shoulder launcher.
func _build_parts(l: GunLook) -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = WOOD
	wood.roughness = 0.6
	var olive := StandardMaterial3D.new()
	olive.albedo_color = OLIVE
	olive.roughness = 0.75
	var y := l.model_offset.y
	match l.parts:
		"mag":
			_part(_box(Vector3(0.05, 0.17, 0.08), _metal), Vector3(0, y - 0.1, -0.2), Vector3(-12, 0, 0))
		"shotgun":
			for s in [-1.0, 1.0]:
				_part(_cyl(0.028, 0.028, 0.72, _metal), Vector3(s * 0.03, y, -0.38), Vector3(90, 0, 0))
			_part(_box(Vector3(0.11, 0.1, 0.24), _metal), Vector3(0, y - 0.01, 0.06), Vector3.ZERO)
			_part(_box(Vector3(0.09, 0.06, 0.22), wood), Vector3(0, y - 0.06, -0.3), Vector3.ZERO)  # pump
			_part(_box(Vector3(0.08, 0.12, 0.3), wood), Vector3(0, y - 0.04, 0.32), Vector3(8, 0, 0))  # stock
		"launcher":
			_part(_cyl(0.065, 0.065, 0.95, olive), Vector3(0, y, -0.22), Vector3(90, 0, 0))
			_part(_cyl(0.08, 0.07, 0.1, olive), Vector3(0, y, -0.68), Vector3(90, 0, 0))  # flared muzzle
			_part(_cyl(0.055, 0.08, 0.12, _metal), Vector3(0, y, 0.3), Vector3(90, 0, 0))  # venturi
			_part(_box(Vector3(0.04, 0.07, 0.1), _metal), Vector3(-0.08, y + 0.1, -0.15), Vector3.ZERO)  # sight
			_part(_box(Vector3(0.05, 0.14, 0.06), _metal), Vector3(0, y - 0.14, -0.05), Vector3(-15, 0, 0))  # grip

func _part(m: Mesh, pos: Vector3, rot_deg: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	_gun.add_child(mi)

static func _box(size: Vector3, mat: Material) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	b.material = mat
	return b

## A round left the barrel toward `target` (world).
func fire(target: Vector3) -> void:
	recoil = look.recoil_kick
	climb = minf(climb + look.recoil_climb, look.climb_max)
	_flash_left = FLASH_TIME
	_flash.visible = true
	_flash.rotation.z = randf() * TAU
	_light.visible = true
	_light.light_energy = look.flash_energy * randf_range(0.8, 1.2)  # no two flashes alike
	last_target = target
	_since_shot = 0.0
	_casings.restart()

func flash_visible() -> bool:
	return _flash.visible

func yaw_node() -> Node3D:
	return _yaw

## World position of the muzzle (tracers start here).
func muzzle_position() -> Vector3:
	return _barrel.to_global(look.muzzle)

func _process(delta: float) -> void:
	recoil = maxf(0.0, recoil - look.recoil_return * delta)
	_barrel.position.z = recoil
	_since_shot += delta
	if _since_shot > CLIMB_HOLD:
		climb = maxf(0.0, climb - look.climb_recover * delta)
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
	var want := -RELOAD_PITCH if reloading else climb  # dip to reload; otherwise ride the muzzle climb
	_pitch.rotation.x = lerpf(_pitch.rotation.x, want, minf(1.0, PITCH_RATE * delta))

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
				img.set_pixel(x, y, Color(a, a, a, a))  # premultiplied: black adds nothing
		_star_tex = ImageTexture.create_from_image(img)
	return _star_tex
