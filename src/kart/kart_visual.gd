class_name KartVisual
extends Node3D
## Visual kart that follows the physics ball: position at the contact point, yaw from heading
## (+ drift offset), up vector slerped to the ground normal. The body is the Garage car
## (data/cars.tres: the scrap kart or a 0.8 road car); every car shares the same physics ball.

const WHEEL_RADIUS := 0.28
const BODY_COLOR := Color(0.55, 0.5, 0.45)

var _kart: Kart
var _wheels: Array[Node3D] = []
var _front_pivots: Array[Node3D] = []
var _body: Node3D
var _spin_angle: float = 0.0
var _body_mat: StandardMaterial3D  ## null while the car is one of REDLINE's (then _shell has the paint)
var _shell: RedlineCarVisual  ## 2.1: the REDLINE model this car wears, or null

func setup(kart: Kart) -> void:
	_kart = kart
	top_level = true
	_build_placeholder()
	var arena := kart.get_parent() as GreyboxArena
	if arena != null:  # Blackout: every kart's headlight comes on, or rivals would be invisible
		arena.floodlights_changed.connect(func(_on: bool) -> void: _on_graphics(GraphicsSettings.current))
	global_transform = Transform3D(Basis(Vector3.UP, kart.heading), kart.get_kart_position())
	reset_physics_interpolation()

## Garage preview: the model without a physics kart (no following, no VFX updates).
func setup_preview() -> void:
	preview_only = true
	_build_placeholder()

## Wreck Echo look: translucent cyan-tinted ghost.
func set_ghost_look(on: bool) -> void:
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).transparency = GHOST_FADE if on else 0.0
	_ghost = on
	_on_graphics(GraphicsSettings.current)

## Garage look (paint, decal) — horn is played by Juice. `number` shows on the Race Number decal.
var look: Dictionary = {}  ## set it before setup() or setup_preview() and the right car is built at once
var decal: Node3D
var is_local: bool = false:  ## the player's own kart (headlight shadows, always a real headlight)
	set(v):
		is_local = v
		_on_graphics(GraphicsSettings.current)
var blob: MeshInstance3D  ## the soft shadow under a body built for RIOT (a REDLINE shell brings its own)
var _halo: Halo  ## the light round its lamps (2.15)
var _ghost: bool = false
var preview_only: bool = false  ## garage turntable: no particles

## Hood decal size (placement per car: data/cars.tres).
const HOOD_SIZE := Vector2(0.8, 0.42)
const DECAL_TEX_PX := 64
const NUMBER_DECAL := 3

func apply_look(p_look: Dictionary, number: int) -> void:
	look = p_look
	_load_body(int(look.get("car", 0)))
	_place_exhaust_fx()
	set_body_color(Prefs.GARAGE.paint(int(look.get("paint", 0))))
	_finish_paint()
	if _shell != null:
		_dress_shell(int(look.get("decal", 0)))
	_apply_parts()
	if decal != null:
		decal.queue_free()
		decal = null
	var kind := int(look.get("decal", 0))
	if kind <= 0 or _body == null or (_shell != null and kind != NUMBER_DECAL):  # its paint shader draws the others
		return
	decal = Node3D.new()
	decal.name = "Decal"
	decal.position = Prefs.GARAGE.CARS.hoods[car_index]
	decal.rotation_degrees = Vector3(Prefs.GARAGE.CARS.hood_tilts[car_index], 0, 0)
	_body.add_child(decal)
	if _far != null:  # far away the decal goes with the rest of the detail
		decal.visibility_parent = decal.get_path_to(_far)
	if kind == NUMBER_DECAL:
		var l := Label3D.new()
		l.text = "%02d" % (number + 1)
		l.pixel_size = 0.004
		l.font_size = 72
		l.outline_size = 12
		l.modulate = Color(0.95, 0.95, 0.9)
		l.rotation_degrees = Vector3(-90, 0, 0)
		l.position.y = 0.002
		decal.add_child(l)
		return
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = HOOD_SIZE
	mi.mesh = q
	mi.position.y = 0.002
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.albedo_texture = _decal_texture(kind)
	m.roughness = 0.6
	mi.material_override = m
	decal.add_child(mi)

## Red, not blown-out white under glow + grading (the model's own lamp emission is too hot).
static var _brake_mat: StandardMaterial3D
## 1.0.18: the tail lamps while braking: the same lamp, glowing much brighter (one shared material).
static func brake_material() -> StandardMaterial3D:
	if _brake_mat == null:
		_brake_mat = taillight_material().duplicate() as StandardMaterial3D
		_brake_mat.albedo_color = Color(0.9, 0.08, 0.05)
		_brake_mat.emission_energy_multiplier = BRAKE_GLOW
	return _brake_mat

static var _tail_mat: StandardMaterial3D
static func taillight_material() -> StandardMaterial3D:
	if _tail_mat == null:
		_tail_mat = StandardMaterial3D.new()
		_tail_mat.albedo_color = Color(0.5, 0.03, 0.02)
		_tail_mat.emission_enabled = true
		_tail_mat.emission = Color(1.0, 0.06, 0.03)
		_tail_mat.emission_energy_multiplier = 1.2
	return _tail_mat

## Stripes (1) or hazard chevrons (2), drawn once per kind and cached.
static var _decal_cache: Dictionary = {}
static func _decal_texture(kind: int) -> ImageTexture:
	if _decal_cache.has(kind):
		return _decal_cache[kind]
	var n := DECAL_TEX_PX
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var c := Color(0, 0, 0, 0)
			if kind == 1:
				var dx := absi(x - n / 2)
				if dx >= n / 16 and dx < n / 6:
					c = Color(0.95, 0.95, 0.92)
			else:
				var band := posmod(x + absi(y - n / 2), n / 4) < n / 8
				c = Color(0.08, 0.08, 0.08) if band else Color(1.0, 0.8, 0.1)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_decal_cache[kind] = tex
	return tex

func body_color() -> Color:
	if _shell != null:
		return _shell.body_color()
	return _body_mat.albedo_color if _body_mat != null else BODY_COLOR

## The REDLINE model this car wears (null on the cars built for RIOT).
func shell() -> RedlineCarVisual:
	return _shell

## A surface's kind: glTF import numbers repeated material names per mesh ("rim2", "plate2" on the
## second wheel / plate), so the trailing digits are dropped (1.0.3 fix: only the first wheel got the
## tread and disc maps, and the right armour plate kept its unpainted grey).
static func surface_kind(surface_name: String) -> String:
	return surface_name.rstrip("0123456789")

## Rim and caliper surfaces of the loaded body: [MeshInstance3D, surface index, "rim" | "caliper"].
var _part_surfaces: Array = []

## Garage rim / caliper colours (1.0.3): a shared material per choice, Stock = the model's own.
func _apply_parts() -> void:
	var g := Prefs.GARAGE
	for p: Array in _part_surfaces:
		var mi: MeshInstance3D = p[0]
		if not is_instance_valid(mi):
			continue
		var m: Material = g.rim_material(int(look.get("rim", 0))) if p[2] == "rim" else g.caliper_material(int(look.get("caliper", 0)))
		mi.set_surface_override_material(int(p[1]), m)
	_far_params()

## Team / paint colour for the body panels.
func set_body_color(c: Color) -> void:
	if _shell != null:
		_shell.set_paint(c)
		return
	_body_mat.albedo_color = c
	_far_params()

## Part of the car itself, not its shadow, a stand-in that only casts one, a flame or the light of its lamps.
func is_solid(mi: MeshInstance3D) -> bool:
	return mi != ground_shadow() and mi != halo() and not _flames.has(mi) \
		and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

## The light round this car's lamps, whoever built its body.
func halo() -> Halo:
	return _shell.halo() if _shell != null else _halo

## Jump straight to the kart (after a teleport) without interpolating across the map.
func snap_to_kart() -> void:
	global_transform = Transform3D(Basis(Vector3.UP, _kart.heading), _kart.get_kart_position())
	reset_physics_interpolation()

## The rotation the visual is steering towards this tick (exposed for tests).
func target_basis() -> Basis:
	var yaw := _kart.heading + deg_to_rad(_kart.tuning.drift_visual_angle) * -_kart.drift_dir
	if _kart.stun_time > 0.0:
		_spin_angle += deg_to_rad(_kart.tuning.stun_spin_rate) * get_physics_process_delta_time()
		yaw += _spin_angle
	else:
		_spin_angle = 0.0
	var up := _kart.visual_up()
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := fwd.cross(up)
	if right.length_squared() < 1e-6:
		up = Vector3.UP
		right = fwd.cross(up)
	right = right.normalized()
	var aligned_fwd := up.cross(right).normalized()
	return Basis(right, up, -aligned_fwd).orthonormalized()

func _physics_process(delta: float) -> void:
	if _kart == null:
		return
	var weight := minf(1.0, _kart.tuning.align_speed * delta)
	var b := global_transform.basis.orthonormalized().slerp(target_basis(), weight)
	global_transform = Transform3D(b, _kart.get_kart_position())
	_animate_wheels(delta)
	_fade_shadow(delta)
	if not _flames.is_empty():
		_update_vfx(delta)
	_update_lights(delta)

# ---------------------------------------------------------------- 1.0.18: brake lights, backfire flames

const BRAKE_GLOW := 3.5  ## tail-lamp emission while braking (1.2 otherwise)
const BRAKE_MIN_SPEED := 1.0  ## m/s: slower than this the pedal holds the car, no lamp change
const BRAKE_DECEL := 6.0  ## m/s² that reads as braking on a car this screen only sees in snapshots
const BRAKE_HOLD := 0.15  ## s the lamps stay lit after the last braking reading
const BACKFIRE_LIFE := 0.14  ## s of flame
var braking: bool = false
var backfires: int = 0
var _tail_surfaces: Array = []  ## [MeshInstance3D, surface]
var _backfire: CPUParticles3D
var _backfire_left: float = 0.0
var _brake_left: float = 0.0
var _last_speed: float = 0.0

func _update_lights(delta: float) -> void:
	var speed := _kart.get_speed()
	var now := false
	if not _kart.ghost and not _kart.disabled and speed > BRAKE_MIN_SPEED:
		if _kart.remote and not is_local:  # no inputs in snapshots: read it from the slowing down
			now = (_last_speed - speed) / maxf(delta, 0.001) > BRAKE_DECEL
		else:
			now = _kart.get_input().throttle < -0.1
	_last_speed = speed
	_brake_left = BRAKE_HOLD if now else maxf(0.0, _brake_left - delta)
	set_braking(now or _brake_left > 0.0)
	if _backfire != null and _backfire_left > 0.0:
		_backfire_left -= delta
		if _backfire_left <= 0.0:
			_backfire.visible = false  # no draw call while there's no flame

func set_braking(on: bool) -> void:
	if on == braking:
		return
	braking = on
	if halo() != null:
		halo().set_braking(on)
	if _shell != null:
		_shell.set_braking(on)
	for t: Array in _tail_surfaces:
		(t[0] as MeshInstance3D).set_surface_override_material(int(t[1]), brake_material() if on else taillight_material())
	_far_params()

func taillight_materials() -> Array[Material]:
	var out: Array[Material] = []
	for t: Array in _tail_surfaces:
		out.append((t[0] as MeshInstance3D).get_surface_override_material(int(t[1])))
	return out

func exhaust_smoke() -> CPUParticles3D:
	return _exhaust

## The engine popped: a short flame out of the exhaust tip(s).
func backfire() -> void:
	backfires += 1
	if _backfire == null or _ghost:
		return
	_backfire.visible = true
	_backfire.restart()
	_backfire_left = BACKFIRE_LIFE + 0.1

## Put the exhaust effects on this car's tips (both of a pair for the flames).
func _place_exhaust_fx() -> void:
	if _exhaust == null or car_index < 0:
		return
	var cars := Prefs.GARAGE.CARS
	var tip: Vector3 = cars.exhausts[car_index] if car_index < cars.exhausts.size() else Vector3(0, 0.6, 1.2)
	var pair: bool = car_index < cars.exhaust_pairs.size() and cars.exhaust_pairs[car_index]
	_exhaust.position = tip
	_tips = 2 if pair else 1
	for i in _flames.size():
		_flames[i].position = tip * Vector3(1.0 - 2.0 * i, 1.0, 1.0)
	if _backfire == null:
		return
	_backfire.position = Vector3(0.0 if pair else tip.x, tip.y, tip.z)
	if pair:
		_backfire.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		_backfire.emission_points = PackedVector3Array([Vector3(tip.x, 0, 0), Vector3(-tip.x, 0, 0)])
	else:
		_backfire.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT

# ---------------------------------------------------------------- 2.15: the soft shadow under the car

const BLOB_Y := 0.02  ## m above the ground
const GHOST_FADE := 0.65  ## how see-through a ghost is
const LEVEL_FALL := 3.0  ## m/s: a car this screen only sees in snapshots stands on the ground below this
static var _feet: Dictionary = {}  ## roster car -> its soft shadow, shared by all cars of that model
var _air: float = 0.0  ## s since the wheels left the ground

## The soft shadow under this car, whoever built its body.
func ground_shadow() -> MeshInstance3D:
	return _shell.ground_shadow() if _shell != null else blob

func _fit_blob() -> void:
	if blob == null or _shell != null or _body == null:
		return
	if not _feet.has(car_index):
		var box := AABB()
		for mi: MeshInstance3D in _body.find_children("*", "MeshInstance3D", true, false):
			var xf := mi.transform
			var up := mi.get_parent() as Node3D
			while up != null and up != _body:
				xf = up.transform * xf
				up = up.get_parent() as Node3D
			box = xf * mi.get_aabb() if box.size == Vector3.ZERO else box.merge(xf * mi.get_aabb())
		var flat := PlaneMesh.new()
		flat.size = Vector2(box.size.x, box.size.z) + Vector2.ONE * ShadeValues.values().car_grow * 2.0
		flat.center_offset = Vector3(box.get_center().x, 0.0, box.get_center().z)
		var quad := ArrayMesh.new()
		quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, flat.get_mesh_arrays())
		quad.surface_set_name(0, "soft_shadow")
		_feet[car_index] = quad
	blob.mesh = _feet[car_index]
	blob.position = Vector3.UP * BLOB_Y

## Gone while the car flies, back as it lands.
func _fade_shadow(delta: float) -> void:
	var flying := not _kart.is_grounded() and not (_kart.remote and absf(_kart.get_velocity().y) < LEVEL_FALL)
	_air = _air + delta if flying else 0.0
	_shadow_gone(_air / ShadeValues.values().car_fade)

func _shadow_gone(share: float) -> void:
	var under := ground_shadow()
	var gone := clampf(share, GHOST_FADE if _ghost else 0.0, 1.0)
	if under != null and under.transparency != gone:
		under.transparency = gone

## Body roll in corners, squat under power, dive under braking (presentation only; the hitbox
## doesn't move): weight transfer makes the cars feel heavier and more real.
const LEAN_ROLL_DEG := 4.5  ## at full steer and top speed
const LEAN_PITCH_DEG := 2.5  ## full throttle / full brake
const LEAN_RATE := 6.0
func _lean(delta: float) -> void:
	if _body == null or _kart == null:
		return
	var inp := _kart.get_input()
	var speed_ratio := clampf(absf(_kart.get_speed()) / _kart.tuning.max_speed, 0.0, 1.0)
	var roll := deg_to_rad(LEAN_ROLL_DEG) * inp.steer * speed_ratio
	var pitch := deg_to_rad(LEAN_PITCH_DEG) * inp.throttle * (1.0 - speed_ratio * 0.5)
	var w := minf(1.0, LEAN_RATE * delta)
	_body.rotation.z = lerpf(_body.rotation.z, roll, w)
	_body.rotation.x = lerpf(_body.rotation.x, pitch, w)

func _animate_wheels(delta: float) -> void:
	_lean(delta)
	if _shell != null:
		_roll_shell(delta)
		return
	var spin := _kart.get_speed() / WHEEL_RADIUS * delta
	for w in _wheels:
		w.rotate_object_local(Vector3.RIGHT, -spin)
	var steer := _kart.get_input().steer * deg_to_rad(STEER_SHOWN)
	for p in _front_pivots:
		p.rotation.y = -steer

const PAINT_DETAIL := "res://assets/textures/rusty_metal_02/rusty_metal_02_1k_"
const PLATE_DEBRIS_LIFE := 2.5  ## s
const WHEEL_NAMES := ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]

var _plates: Array[MeshInstance3D] = []
var _drift_sparks: Array[CPUParticles3D] = []
var _flames: Array[MeshInstance3D] = []  ## one at each exhaust tip while boosting (2.15)
var _burn: float = 0.0
var _exhaust: CPUParticles3D
## Drift charge colours (ART_DIRECTION.md): tier 1 cyan, tier 2 magenta, tier 3 white-hot.
const DRIFT_TIER_COLORS: Array[Color] = [Color(1.0, 0.75, 0.3), Color(0.2, 0.9, 1.0), Color(1.0, 0.25, 0.75), Color(1.0, 1.0, 0.95)]
const FLAME_LENGTH := 1.05  ## m at full burn
const FLAME_COLORS: Array[Color] = [Color(0.02, 0.5, 1.0), Color(1.0, 0.04, 0.5), Color(1.0, 0.72, 0.4)]  ## by tier: cyan, magenta, white-hot
var _tips: int = 1  ## exhaust pipes of this car
var _headlight: SpotLight3D

## What burns at the exhaust while the car boosts (none where nothing is dressed).
func boost_flames() -> Array[MeshInstance3D]:
	return _flames

func _build_placeholder() -> void:
	_load_body(int(look.get("car", 0)))
	blob = MeshInstance3D.new()
	blob.name = "BlobShadow"
	blob.material_override = RedlineCarVisual.shadow_material()
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blob)
	_fit_blob()
	_link_far()
	if not GreyboxArena.wants_dressing() or preview_only:
		GraphicsSettings.changed.connect(_on_graphics)
		return  # headless / garage preview: no particles to simulate
	for x in [-0.68, 0.68]:
		var sp := _particles(16, 0.35, Color(1.0, 0.75, 0.3), 0.05)
		sp.position = Vector3(x, 0.08, 0.75)
		sp.direction = Vector3(0, 0.6, 1)
		sp.spread = 35.0
		sp.initial_velocity_min = 3.0
		sp.initial_velocity_max = 6.0
		sp.gravity = Vector3(0, -9, 0)
		_drift_sparks.append(sp)
	for side: float in [1.0, -1.0]:
		var f := MeshInstance3D.new()
		f.name = "Flame%d" % _flames.size()
		f.mesh = RedlineFxArt.flame(RedlineCarFx.FLAME_WIDTH)
		f.material_override = RedlineCarFx.material("flame")
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.custom_aabb = RedlineCarFx.FLAME_BOX
		f.scale = Vector3(Prefs.GARAGE.CARS.spec_scale, Prefs.GARAGE.CARS.spec_scale, FLAME_LENGTH)
		f.set_instance_shader_parameter(&"seed", side * 1.7)
		f.visible = false  # no draw call while there's no flame
		add_child(f)
		_flames.append(f)
	_exhaust = _particles(10, 1.0, Color(0.3, 0.3, 0.32, 0.22), 0.07)
	_exhaust.position = Vector3(0.22, 0.75, 1.25)
	_exhaust.direction = Vector3(0, 1, 0.6)
	_exhaust.initial_velocity_min = 0.6
	_exhaust.initial_velocity_max = 1.2
	_exhaust.gravity = Vector3(0, 0.6, 0)
	_exhaust.emitting = true
	_backfire = _particles(14, BACKFIRE_LIFE, Color(1.0, 0.55, 0.15), 0.16)  # 1.0.18
	_backfire.one_shot = true
	_backfire.explosiveness = 0.9
	_backfire.direction = Vector3(0, 0.1, 1)
	_backfire.spread = 15.0
	_backfire.initial_velocity_min = 3.0
	_backfire.initial_velocity_max = 6.0
	_backfire.visible = false
	_place_exhaust_fx()
	_link_far()
	GraphicsSettings.changed.connect(_on_graphics)
	_on_graphics(GraphicsSettings.current)

## (Re)build the visible body for roster car `car` (0 = scrap kart). Looks only: the physics ball
## and hitbox never change. Keeps paint colour, ghost look and plate state behaviour.
var car_index: int = -1
func _load_body(car: int) -> void:
	var roster := Prefs.GARAGE.CARS
	car = posmod(car, roster.count())
	if car == car_index and _body != null:
		return
	var color := body_color()
	_shell = null
	_halo = null
	for g: GeometryInstance3D in [_exhaust, blob]:
		if g != null:
			g.visibility_parent = NodePath()  # they outlive the body: let go of the old far mesh first
	if _body != null:
		remove_child(_body)
		_body.queue_free()
	_wheels.clear()
	_part_surfaces.clear()
	_tail_surfaces.clear()
	_front_pivots.clear()
	_plates.clear()
	decal = null
	car_index = car
	if not roster.spec(car).is_empty():
		_load_shell(car, color)
		return
	_body = (load(roster.models[car]) as PackedScene).instantiate()
	_body.name = "Body"
	add_child(_body)
	_body_mat = _kart_paint() if roster.ids[car] == "scrap_kart" else _car_paint()
	_body_mat.albedo_color = color
	_finish_paint()  # before anything wears it: each half-finished state would be a shader of its own
	for mi: MeshInstance3D in _body.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var n := surface_kind(mi.mesh.surface_get_name(i))
			if n == "paint" or n == "plate":
				mi.set_surface_override_material(i, _body_mat)
			elif n == "taillight":
				mi.set_surface_override_material(i, brake_material() if braking else taillight_material())
				_tail_surfaces.append([mi, i])
			elif CarMaterials.for_surface(n) != null:  # tyres, discs, glass (0.14.2)
				mi.set_surface_override_material(i, CarMaterials.for_surface(n))
			elif n == "rim" or n == "caliper":  # Garage colours (1.0.3)
				_part_surfaces.append([mi, i, n])
		if mi.name.begins_with("HullPlate"):
			_plates.append(mi)
	# Wheels: pivot (steer) -> spinner (roll) -> mesh.
	for wn: String in WHEEL_NAMES:
		var w := _body.find_child(wn, true, false) as Node3D
		if w == null:
			continue
		var pivot := Node3D.new()
		pivot.position = w.position
		_body.add_child(pivot)
		var spinner := Node3D.new()
		pivot.add_child(spinner)
		w.reparent(spinner, false)
		w.position = Vector3.ZERO
		_wheels.append(spinner)
		if wn.contains("F"):
			_front_pivots.append(pivot)
	_fit_blob()
	_mount_turret()
	_add_headlight()
	_add_halo()
	_build_far()
	if _ghost:
		set_ghost_look(true)
	_on_graphics(GraphicsSettings.current)

## 2.1 (owner: REDLINE's cars in RIOT): the body is a REDLINE car, scaled to RIOT's yard, with its own paint,
## glass, wheels and three levels of detail; the gun, the headlight and every effect are RIOT's.
func _load_shell(car: int, color: Color) -> void:
	var roster := Prefs.GARAGE.CARS
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_body_mat = null
	_shell = RedlineCarVisual.new()
	_shell.name = "Shell"
	_shell.scale = Vector3.ONE * roster.spec_scale
	_shell.preview_only = preview_only or is_local  # always in full detail
	_shell.ribbons = false
	_body.add_child(_shell)
	_shell.set_physics_process(false)  # it follows this node
	_shell.show_car(RedlineCars.car(roster.spec(car)))
	_shell.set_paint(color)
	_shell.set_braking(braking)
	turret = Turret.new()
	_body.add_child(turret)
	turret.position = roster.turrets[car] - Vector3(0, TURRET_SINK, 0)
	_add_headlight()
	_far = null
	if _ghost:
		set_ghost_look(true)
	_on_graphics(GraphicsSettings.current)

func _dress_shell(kind: int) -> void:
	var g := Prefs.GARAGE
	var m := _shell.paint_material() as ShaderMaterial
	RedlineMaterials.set_paint(m, body_color())
	g.apply_lacquer(m, int(look.get("finish", 0)))
	m.set_shader_parameter(&"livery", kind if kind != NUMBER_DECAL else 0)
	var rim := int(look.get("rim", 0))
	var cal := int(look.get("caliper", 0))
	_shell.set_trim(g.rim_colors[posmod(rim, g.rim_colors.size())] if rim > 0 else Color.TRANSPARENT,
		g.caliper_colors[posmod(cal, g.caliper_colors.size())] if cal > 0 else Color.TRANSPARENT)

func _roll_shell(delta: float) -> void:
	var radii := _shell.wheel_radii()
	var dist := _kart.get_speed() * delta / _shell.scale.x
	var t := _shell.wheel_turn()
	_shell.pose_wheels(Vector3(-_kart.get_input().steer * deg_to_rad(STEER_SHOWN),
		wrapf(t.y - dist / radii[0], -PI, PI), wrapf(t.z - dist / radii[2], -PI, PI)))
	_shell.lay_shadow(_body.basis)

func _add_headlight() -> void:
	var roster := Prefs.GARAGE.CARS
	_headlight = SpotLight3D.new()
	_headlight.name = "Headlight"
	_headlight.position = roster.headlights[car_index]
	_headlight.spot_range = 24.0
	_headlight.spot_angle = 34.0
	_headlight.light_energy = 3.5
	_headlight.light_color = Color(1.0, 0.93, 0.8)
	_body.add_child(_headlight)

func _add_halo() -> void:
	var roster := Prefs.GARAGE.CARS
	_halo = Halo.of_car(roster.ids[car_index], roster.lamps_of(roster.lamps_head, car_index), roster.lamps_of(roster.lamps_tail, car_index), roster.spec_scale)
	_halo.set_braking(braking)
	_body.add_child(_halo)

## Roof turret: on top of the body (its highest point), a little behind the middle.
const TURRET_SINK := 0.02  ## m the mount is let into the roof
const STEER_SHOWN := 25.0  ## deg the front wheels turn at full lock
var turret: Turret
func _mount_turret() -> void:
	turret = Turret.new()
	_body.add_child(turret)
	turret.position = Prefs.GARAGE.CARS.turrets[car_index]

## Where the gun belongs on this body, for tools/models/bake_far.gd: it reads the model back from the
## renderer, which every kart did as it appeared until 2.13.1.
func measure_turret() -> Vector3:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in _body.find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("Wheel") or mi == _far or (turret != null and turret.is_ancestor_of(mi)):
			continue
		var bb := (_body.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb() if mi.is_inside_tree() else mi.transform * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var tz := box.get_center().z + box.size.z * 0.08
	return Vector3(0.0, _roof_height(tz, box.end.y) - TURRET_SINK, tz)

## 1.0: the roof right under the turret (cabin glass or roof panel), not the car's highest point anywhere
## (a tall rear wing used to leave the turret hovering above the canopy).
const ROOF_WINDOW := 0.28  ## m around the turret, in x and z
func _roof_height(tz: float, fallback: float) -> float:
	var top := -INF
	for mi: MeshInstance3D in _body.find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("Wheel") or mi.name.begins_with("HullPlate") or mi == _far or (turret != null and turret.is_ancestor_of(mi)):
			continue
		var xf := mi.transform
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var w := xf * v
				if absf(w.x) < ROOF_WINDOW and absf(w.z - tz) < ROOF_WINDOW:
					top = maxf(top, w.y)
	return top if top > -INF else fallback

func _blackout() -> bool:
	var arena := _kart.get_parent() as GreyboxArena if _kart != null else null
	return arena != null and not arena.floodlights_on()

# ---------------------------------------------------------------- 1.0.27: far level of detail (CarLod)

var _far: MeshInstance3D  ## the whole car as one mesh far from the camera; null on the Garage turntable

## The far mesh (null in the Garage preview). Its PAINT_SURFACE wears this car's paint material.
func far_body() -> MeshInstance3D:
	return _far

## Rival cars only: the Garage turntable never switches, and your own car is hidden from the switch
## (a far mesh with visible = false drops out of the renderer's visibility dependencies).
func _build_far() -> void:
	_far = null
	if preview_only:
		return
	_far = MeshInstance3D.new()
	_far.name = "FarBody"
	_far.mesh = CarLod.body_mesh(car_index)
	_far.set_surface_override_material(CarLod.PAINT_SURFACE, _body_mat)
	_far.visibility_range_begin_margin = CarLod.HYSTERESIS
	_body.add_child(_far)
	_link_far()
	_far_params()

## Every detailed part (and the always-on exhaust smoke) shows only while the far mesh is hidden by
## being closer than its range: Godot's HLOD visibility parent, no script per frame. The turret links
## its own parts to its own far mesh; the headlight (a light) and the drift / boost / backfire effects
## (cues worth seeing far away, and no draw while idle) stay as they are.
func _link_far() -> void:
	if _far == null:
		return
	for n in _body.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g == _far or (turret != null and turret.is_ancestor_of(g)):
			continue
		g.visibility_parent = g.get_path_to(_far)
	for g: GeometryInstance3D in [_exhaust, blob]:  # a far car's soft shadow is a pixel or two: not worth a draw
		if g != null:
			g.visibility_parent = g.get_path_to(_far)

## Per-car looks of the shared far material (instance uniforms): plate paint, Garage rims and calipers,
## tail-lamp glow, which hull plates are on.
func _far_params() -> void:
	if _far == null:
		return
	var g := Prefs.GARAGE
	var rim := g.rim_material(int(look.get("rim", 0)))
	var cal := g.caliper_material(int(look.get("caliper", 0)))
	var plates := 0
	for i in _plates.size():
		if _plates[i].visible:
			plates |= 1 << i
	_far.set_instance_shader_parameter(&"paint", body_color())
	_far.set_instance_shader_parameter(&"rim", Color(rim.albedo_color, 1.0) if rim != null else Color(0, 0, 0, 0))
	_far.set_instance_shader_parameter(&"caliper", Color(cal.albedo_color, 1.0) if cal != null else Color(0, 0, 0, 0))
	_far.set_instance_shader_parameter(&"tail_glow", (brake_material() if braking else taillight_material()).emission_energy_multiplier)
	_far.set_instance_shader_parameter(&"plates", plates)

func _apply_far_distance(p: GraphicsPreset) -> void:
	var d := p.car_lod_distance if p != null else 0.0
	var on := _far != null and d > 0.0 and not is_local
	if _far != null:
		_far.visible = on
		_far.visibility_range_begin = d
	if turret != null and is_instance_valid(turret):
		turret.set_far_lod(d if on or (_shell != null and not is_local and not preview_only) else 0.0)

## What the paint's own texture does to its colour (the far hull plates wear the paint flat): the
## scrap kart paints over rusty panels, road cars are clean.
static func paint_tint(car: int) -> Color:
	if Prefs.GARAGE.CARS.ids[posmod(car, Prefs.GARAGE.CARS.count())] == "scrap_kart":
		return CarLod.texture_mean(load(PAINT_DETAIL + "albedo.jpg"))
	return Color.WHITE

## Scrap kart: painted, slightly rusty panels (team/paint colour over the rusty-metal maps).
func _kart_paint() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(PAINT_DETAIL + "albedo.jpg")
	m.normal_enabled = true
	m.normal_texture = load(PAINT_DETAIL + "normal.jpg")
	m.roughness_texture = load(PAINT_DETAIL + "orm.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic = 0.45
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 1.5
	m.vertex_color_use_as_albedo = true  # the model's own shade (tools/models/bake_shade.gd)
	return m

func _finish_paint() -> void:
	if _body_mat == null:
		return
	var finish := int(look.get("finish", 0))
	Prefs.GARAGE.apply_finish(_body_mat, finish)
	if Prefs.GARAGE.CARS.ids[car_index] != "scrap_kart":  # the kart keeps its rusty-panel maps
		CarMaterials.set_flake(_body_mat, Prefs.GARAGE.flake(finish))

## Road cars: glossy clear-coated paint that catches the floodlights and wet reflections.
func _car_paint() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.metallic = 0.55
	m.roughness = 0.28
	m.clearcoat_enabled = true
	m.clearcoat = 0.8
	m.clearcoat_roughness = 0.15
	m.vertex_color_use_as_albedo = true  # the model's own shade (tools/models/bake_shade.gd)
	return m

func _particles(amount: int, life: float, color: Color, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.local_coords = false
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 6
	m.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = mat
	p.mesh = m
	p.color = color
	add_child(p)  # on the visual root, so swapping the car body keeps the effects
	return p

## Drift sparks by charge tier, boost flames in the colour of the tier, exhaust (local presentation).
func _update_vfx(delta: float) -> void:
	var drifting := _kart.is_drifting() and not _kart.ghost
	for sp in _drift_sparks:
		sp.emitting = drifting
		if drifting:
			sp.color = DRIFT_TIER_COLORS[clampi(_kart.drift_tier, 0, 3)]
	var want := 1.0 if _kart.is_boosting() and not _kart.ghost and not _kart.disabled else 0.0
	_burn = move_toward(_burn, want, (RedlineCarFx.LIT_RISE if want > _burn else RedlineCarFx.LIT_FALL) * delta)
	for i in _flames.size():
		var f := _flames[i]
		f.visible = _burn > 0.01 and i < _tips
		if f.visible:
			f.set_instance_shader_parameter(&"power", _burn)
			if want > 0.0:
				f.set_instance_shader_parameter(&"tint", FLAME_COLORS[clampi(_kart.boost_tier, 1, FLAME_COLORS.size()) - 1])
	_exhaust.emitting = not _kart.ghost and not _kart.disabled

func _on_graphics(p: GraphicsPreset) -> void:
	if p != null and _exhaust != null and is_instance_valid(_exhaust):
		_exhaust.amount = maxi(2, int(10 * p.particle_scale))
		for sp in _drift_sparks:
			sp.amount = maxi(4, int(16 * p.particle_scale))
	if p != null and _headlight != null:
		_headlight.shadow_enabled = p.headlight_shadows and is_local
		_headlight.visible = (is_local or p.rival_headlights or _blackout()) and not _ghost
	if blob != null:
		blob.visible = _shell == null
	if _shell != null:
		_shell.preview_only = preview_only or is_local
		_shell._on_graphics(p)
	if p != null and ground_shadow() != null:
		ground_shadow().visible = p.blob_shadows
	if halo() != null:
		halo().out = _ghost
	_apply_far_distance(p)

## Show `count` armour plates; plates that come off fly away as cosmetic debris (client-side only).
func set_plates(count: int, max_plates: int) -> void:
	for i in _plates.size():
		# Glass Hull (1 plate max): one plate shown on each side while alive.
		var should_show := i < count or (max_plates < 2 and count > 0)
		var plate := _plates[i]
		if plate.visible and not should_show:
			_spawn_debris(plate)
		plate.visible = should_show
	_far_params()

func _spawn_debris(plate: MeshInstance3D) -> void:
	var rb := RigidBody3D.new()
	rb.collision_layer = 0
	rb.collision_mask = 1
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.05, 0.3, 1.1)
	shape.shape = bs
	rb.add_child(shape)
	var copy := MeshInstance3D.new()
	copy.mesh = plate.mesh
	copy.material_override = _body_mat
	rb.add_child(copy)
	var holder: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	holder.add_child(rb)
	rb.global_transform = plate.global_transform
	var out := (plate.global_position - global_position).normalized()
	rb.linear_velocity = out * 4.0 + Vector3.UP * 4.0
	rb.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	get_tree().create_timer(PLATE_DEBRIS_LIFE).timeout.connect(rb.queue_free)

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	mi.mesh = box
	mi.position = pos
	parent.add_child(mi)
	return mi
