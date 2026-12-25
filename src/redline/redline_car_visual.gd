class_name RedlineCarVisual
extends KartVisual
## What a REDLINE car looks like: the spec's own model (tools/blender/, docs/redline/CONTRACT.md, "Car
## model") with its paint, visible upgrades, three levels of detail, turning and steering wheels at their
## true size, body movement, lamps and a contact shadow. Presentation only; nothing here moves the car.

const RULES: RedlineVisualRules = preload("res://data/redline/car_visual.tres")
const FALLBACK := "res://assets/models/redline/falcata_v10.glb"  ## worn by a car whose own model isn't made yet
const WHEELS: Array[String] = ["FL", "FR", "RL", "RR"]
const UPGRADE_PREFIX := "Up_"
const SHADOW_TEX := Vector2i(48, 96)
const G := 9.81
const POLICE_LIVERY := 3

var spec: RedlineCarSpec
var levels: Dictionary = {}
var _paint: ShaderMaterial
var _chassis: Node3D  ## everything that leans on the springs: body, upgrades, lamps, markers
var _bodies: Array[MeshInstance3D] = [null, null, null]  ## LOD0..2
var _wheel_meshes: Array[MeshInstance3D] = [null, null]  ## all four wheels and brakes: near, far
var _radii: PackedFloat32Array = []
var _ups: Array[MeshInstance3D] = []
var _dressed: Array[MeshInstance3D] = []  ## everything that wears the shared parts material
var _turn: Vector3 = Vector3.ZERO  ## steering, front roll, rear roll (rad), as the shader gets them
var _rim: Color
var _caliper: Color
var _shadow: MeshInstance3D
var _casters: Array[MeshInstance3D] = []  ## stand-ins that only cast the near car's sun shadow
var _far_caster: MeshInstance3D  ## a rival's: the far mesh, wheels and all in one (2.2.3)
var _steer_shown: float = 0.0
var _roof: float = 0.0
var _roof_told: bool = false
var _travel: float = 0.0  ## m driven (wrapped): the street slides through the lacquer with it
var _box: AABB
var _flip_axis: Vector3 = Vector3.FORWARD
var _style: Dictionary = {}  ## the look the livery comes from
var police: bool = false  ## livery and flashing lights of a patrol car
var ribbons: bool = true  ## light behind the tail lamps at speed (set before show_car; RIOT's cars have none)
var _flip: float = 0.0  ## rad a trick has turned the car, as shown
var wear: RedlineWear = RedlineWear.new()  ## dents, scrapes and dirt of this race
var _skin: Array[MeshInstance3D] = []  ## what shows them: the three bodies and the upgrades
var _was_wrecked: bool = false

# ---------------------------------------------------------------- KartVisual's public API

func _build_placeholder() -> void:
	var car := _kart as RedlineCar
	show_car(car.spec if car != null and car.spec != null else RedlineCars.cars()[0])
	if car != null and not car.car_look.is_empty():
		_wear(car.car_look)
	if not preview_only and GreyboxArena.wants_dressing():
		_backfire = _particles(14, BACKFIRE_LIFE, Color(1.0, 0.55, 0.15), 0.14)
		_backfire.one_shot = true
		_backfire.explosiveness = 0.9
		_backfire.direction = Vector3(0, 0.1, 1)
		_backfire.spread = 15.0
		_backfire.initial_velocity_min = 3.0
		_backfire.initial_velocity_max = 6.0
		_backfire.visible = false
		_place_exhaust_fx()
	if car != null and not preview_only:
		car.wall_hit.connect(_on_wall_hit)
		car.car_hit.connect(_on_car_hit)
		car.wrecked.connect(_on_wrecked)
	if not GraphicsSettings.changed.is_connected(_on_graphics):
		GraphicsSettings.changed.connect(_on_graphics)
	_on_graphics(GraphicsSettings.current)

## A look is the player's LAN look with the car under RedlineCars.LOOK_KEY, or that part on its own.
func apply_look(p_look: Dictionary, _number: int) -> void:
	look = p_look
	var own: Variant = p_look.get(RedlineCars.LOOK_KEY, null)
	if own == null and p_look.get("car") is String:
		own = p_look
	if own == null and _kart is RedlineCar:
		own = (_kart as RedlineCar).car_look
	_wear(RedlineCars.sanitize_look(own))

func _wear(d: Dictionary) -> void:
	show_car(RedlineCars.car(str(d["car"])))
	_style = d
	set_paint(Color.html(str(d["paint"])))
	set_upgrades(d["levels"])

func body_color() -> Color:
	return _paint.get_shader_parameter(&"paint") if _paint != null else BODY_COLOR

func set_body_color(c: Color) -> void:
	set_paint(c)

func set_paint(c: Color) -> void:
	RedlineMaterials.set_paint(_paint, c)
	RedlineMaterials.dress(_paint, _style, c)
	if police:
		_paint.set_shader_parameter(&"livery", POLICE_LIVERY)

## The pattern, its colour and the finish (RedlineLivery's keys).
func set_style(d: Dictionary) -> void:
	_style = d
	set_paint(body_color())

## Levels you can see: "Up_Aero3" shows from aero level 3; tyres change the rims, brakes the calipers.
func set_upgrades(p_levels: Dictionary) -> void:
	levels = RedlineUpgrades.sanitize(p_levels)
	for mi in _ups:
		var n := String(mi.name).trim_prefix(UPGRADE_PREFIX)
		var path := n.rstrip("0123456789")
		mi.visible = int(levels.get(path.to_lower(), 0)) >= int(n.trim_prefix(path))
	_rim = _step_color(int(levels.get("tyres", 0)), RULES.rim_levels, RULES.rim_colors, RULES.rim_stock.get(str(spec.id), RULES.rim_plain))
	_caliper = _step_color(int(levels.get("brakes", 0)), RULES.caliper_levels, RULES.caliper_colors, RULES.caliper_stock)
	for mi in _dressed:
		mi.set_instance_shader_parameter(&"rim_color", _rim)
		mi.set_instance_shader_parameter(&"caliper_color", _caliper)

func rim_color() -> Color:
	return _rim

func caliper_color() -> Color:
	return _caliper

## RIOT's garage colours over the car's own; pass alpha 0 to keep what the car came with.
func set_trim(rim: Color, caliper: Color) -> void:
	set_upgrades(levels)
	_rim = rim if rim.a > 0.0 else _rim
	_caliper = caliper if caliper.a > 0.0 else _caliper
	for mi in _dressed:
		mi.set_instance_shader_parameter(&"rim_color", _rim)
		mi.set_instance_shader_parameter(&"caliper_color", _caliper)

## The shadow under the car stays flat on the road whatever its parent does (RIOT leans the whole car).
func ground_shadow() -> MeshInstance3D:
	return _shadow

func _fade_shadow(delta: float) -> void:
	if _shadow == null:
		return
	if _kart is RedlineCar:
		_shadow_gone((_kart as RedlineCar).air_time / RULES.shadow_fade_air)
	else:
		super._fade_shadow(delta)

func lay_shadow(parent_tilt: Basis) -> void:
	_shadow.basis = parent_tilt.inverse()

static func _step_color(level: int, steps: Array[int], colors: Array[Color], stock: Color) -> Color:
	var c := stock
	for i in steps.size():
		if level >= steps[i]:
			c = colors[i]
	return c

func exhaust_points() -> Array[Node3D]:
	return _markers("Exhaust_")

func nitro_points() -> Array[Node3D]:
	return _markers("Nitro_")

func headlight_points() -> Array[Node3D]:
	return _markers("Headlight_")

func taillight_points() -> Array[Node3D]:
	return _markers("Taillight_")

func hood_cam() -> Node3D:
	return _chassis.get_node_or_null(^"Hood_Cam") as Node3D

func driver_cam() -> Node3D:
	return _chassis.get_node_or_null(^"Driver_Cam") as Node3D

## The body's box in the car's own space (no wheels, no upgrades).
func body_aabb() -> AABB:
	return _box

## The body mesh of a level of detail (0 = full).
func lod_body(level: int) -> MeshInstance3D:
	return _bodies[level]

func set_braking(on: bool) -> void:
	if on == braking:
		return
	braking = on
	for mi in _dressed:
		mi.set_instance_shader_parameter(&"braking", 1.0 if on else 0.0)
	_halo.set_braking(on)

## A patrol car (Blue Lights): squares along the doors, a bar of lamps on the roof.
func set_police(on: bool) -> void:
	police = on
	set_paint(body_color())
	var old := _chassis.get_node_or_null(^"Beacons")
	if on and old == null:
		_chassis.add_child(RedlineBeacons.make(spec.roof, _box, get_instance_id()))
	elif not on and old != null:
		old.queue_free()

## For tools/models/bake_far.gd.
func measure_roof() -> Vector3:
	return RedlineBeacons.measure_roof(_bodies[2] if _bodies[2] != null else _bodies[0], _box)

func paint_material() -> Material:
	return _paint

func boost_step() -> int:
	var car := _kart as RedlineCar
	return maxi(car.nitro_level, RedlineCar.BURN) if car != null and car.nitro_active else 0

func boost_color(step: int) -> Color:
	return RedlineCarFx.LEVEL_COLORS[clampi(step, 0, RedlineCarFx.LEVEL_COLORS.size() - 1)]

func travel() -> float:
	return _travel

func shown_upgrades() -> int:
	return _ups.reduce(func(n: int, mi: MeshInstance3D) -> int: return n + int(mi.visible), 0)

## How far the wheels are turned (rad): steering (+ = left), front axle's roll, rear axle's roll.
func wheel_turn() -> Vector3:
	return _turn

## Draw calls of the car at a level of detail (0..2), contact shadow and shown upgrades included.
func draws(level: int) -> int:
	var n := _surfaces(_bodies[level]) + _surfaces(_shadow)
	if level < 2:
		n += _surfaces(_wheel_meshes[level])
		for u in _ups:
			if u.visible and (level == 0 or _seen_far(u)):
				n += _surfaces(u)
	return n

static func _surfaces(mi: MeshInstance3D) -> int:
	return mi.mesh.get_surface_count()

## Wheel radius (m), front-left, front-right, rear-left, rear-right.
func wheel_radii() -> PackedFloat32Array:
	return _radii

func _markers(prefix: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in _chassis.get_children():
		if n.name.begins_with(prefix):
			out.append(n as Node3D)
	return out

# ---------------------------------------------------------------- building the car

## A model file for `s`, always one that exists (cars whose model isn't made yet borrow another).
static func model_path(s: RedlineCarSpec) -> String:
	if ResourceLoader.exists(s.model):
		return s.model
	if ResourceLoader.exists(FALLBACK):
		return FALLBACK
	for c in RedlineCars.cars():
		if ResourceLoader.exists(c.model):
			return c.model
	return ""

func show_car(s: RedlineCarSpec) -> void:
	if s == spec and _body != null:
		return
	spec = s
	car_index = s.order
	var color := body_color() if _paint != null else s.default_paint
	if _paint == null:
		_paint = RedlineMaterials.paint(color)
	if _body != null:
		remove_child(_body)
		_body.queue_free()
	for list: Array in [_ups, _dressed, _casters, _skin]:
		list.clear()
	_radii.clear()
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_chassis = Node3D.new()
	_chassis.name = "Chassis"
	_body.add_child(_chassis)
	var model := (load(model_path(s)) as PackedScene).instantiate() as Node3D
	for n: Node in model.get_children():
		n.owner = null
		model.remove_child(n)
		_chassis.add_child(n)
		if n is MeshInstance3D:
			_dress(n as MeshInstance3D)
	model.free()
	for i in 3:
		_bodies[i] = _chassis.get_node_or_null("Body" + ("" if i == 0 else "_LOD%d" % i)) as MeshInstance3D
	_box = _bodies[0].transform * _bodies[0].get_aabb()
	_skin.append_array(_bodies.filter(func(b: MeshInstance3D) -> bool: return b != null) + _ups)
	wear.clear()
	_roof_told = false
	_mount_wheels()
	_add_casters()
	_add_headlight()
	_add_halo()
	_add_shadow()
	set_upgrades(levels)
	_place_exhaust_fx()
	if police:
		set_police(true)
	if _ghost:
		set_ghost_look(true)
	_on_graphics(GraphicsSettings.current)

func _dress(mi: MeshInstance3D) -> void:
	if mi.name.begins_with(UPGRADE_PREFIX):
		_ups.append(mi)
	for i in mi.mesh.get_surface_count():
		match mi.mesh.surface_get_name(i).rstrip("0123456789"):
			"paint":
				mi.set_surface_override_material(i, _paint)
			"glass":
				mi.set_surface_override_material(i, RedlineMaterials.glass())
			_:
				mi.set_surface_override_material(i, RedlineMaterials.parts())
				if not _dressed.has(mi):
					_dressed.append(mi)
	mi.set_instance_shader_parameter(&"braking", 1.0 if braking else 0.0)

## Wheels and brakes stay level while the body leans. They are one mesh: parts.gdshader rolls and steers it
## about the hubs, which are also marker nodes (Wheel_FL.., Brake_FL..) for the effects.
func _mount_wheels() -> void:
	for n: String in ["Wheels", "Wheels_LOD1"]:
		var mi := _chassis.get_node(n) as MeshInstance3D
		_chassis.remove_child(mi)
		_body.add_child(mi)
		mi.extra_cull_margin = RULES.wheel_cull_margin
		_wheel_meshes[0 if n == "Wheels" else 1] = mi
	for w in WHEELS:
		for prefix: String in ["Wheel_", "Brake_"]:
			var hub := _chassis.get_node(prefix + w) as Node3D
			_chassis.remove_child(hub)
			_body.add_child(hub)
			if prefix == "Wheel_":
				_radii.append(hub.position.y)
	for mi in _dressed:
		mi.set_instance_shader_parameter(&"hub_front", (_body.get_node(^"Wheel_FR") as Node3D).position)
		mi.set_instance_shader_parameter(&"hub_rear", (_body.get_node(^"Wheel_RR") as Node3D).position)
	pose_wheels(Vector3.ZERO)

## Steering, front roll, rear roll (rad).
func pose_wheels(turn: Vector3) -> void:
	_turn = turn
	for mi in _wheel_meshes:
		mi.set_instance_shader_parameter(&"wheel_turn", _turn)
	for mi in _casters:
		mi.set_instance_shader_parameter(&"wheel_turn", _turn)

func _add_headlight() -> void:
	var at := Vector3.ZERO
	var lamps := headlight_points()
	for l in lamps:
		at += l.position / lamps.size()
	_headlight = SpotLight3D.new()
	_headlight.name = "Headlight"
	_headlight.position = at
	_headlight.rotation.x = -RULES.beam_drop
	_headlight.spot_range = RULES.beam_range
	_headlight.spot_angle = RULES.beam_angle
	_headlight.light_energy = RULES.beam_energy
	_headlight.light_color = Color(0.93, 0.96, 1.0)
	_headlight.visible = false
	_chassis.add_child(_headlight)

## The lamps' light in the air, and the ribbons a fast car draws with it (RedlineCarFx says how long they are).
func _add_halo() -> void:
	var at: Array = [headlight_points(), taillight_points()].map(func(marks: Array[Node3D]) -> Array[Vector3]:
		var out: Array[Vector3] = []
		for m in marks:
			out.append(m.position)
		return out)
	_halo = Halo.of_car("%s %s" % [spec.id, ribbons], at[0], at[1], 1.0, ribbons)
	_halo.set_braking(braking)
	_chassis.add_child(_halo)

## How far the body leans back on its springs (rad).
func pitch() -> float:
	return _chassis.rotation.x

## The sun's shadow of the full-detail car comes from its LOD1 meshes: a third of the triangles in every shadow
## pass, and solid panes, so no light falls through the cabin. A rival's comes from the far mesh, a sixth of that.
func _add_casters() -> void:
	for pair: Array in [[_bodies[0], _bodies[1]], [_wheel_meshes[0], _wheel_meshes[1]]]:
		var near := pair[0] as MeshInstance3D
		var stand_in := (pair[1] as MeshInstance3D).duplicate() as MeshInstance3D
		stand_in.name = near.name + "_Shadow"
		stand_in.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		near.get_parent().add_child(stand_in)
		_casters.append(stand_in)
		if near == _wheel_meshes[0]:
			_dressed.append(stand_in)
	_far_caster = null
	if _bodies[2] != null:
		_far_caster = _bodies[2].duplicate() as MeshInstance3D
		_far_caster.name = "Body_FarShadow"
		_far_caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_bodies[2].get_parent().add_child(_far_caster)

## A soft dark patch on the road under the car: one blended quad, on every preset (the sun's shadow map is
## too coarse for the last few centimetres).
func _add_shadow() -> void:
	_shadow = MeshInstance3D.new()
	_shadow.name = "ContactShadow"
	var q := PlaneMesh.new()
	q.size = Vector2(_box.size.x, _box.size.z) + Vector2.ONE * RULES.shadow_grow * 2.0
	_shadow.mesh = q
	_shadow.position = Vector3(_box.get_center().x, 0.015, _box.get_center().z)
	_shadow.material_override = shadow_material()
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(_shadow)

static var _shadow_mat: StandardMaterial3D
static func shadow_material() -> StandardMaterial3D:
	if _shadow_mat == null:
		var img := Image.create(SHADOW_TEX.x, SHADOW_TEX.y, false, Image.FORMAT_LA8)
		var half := Vector2(0.5, 0.5)
		for y in SHADOW_TEX.y:
			for x in SHADOW_TEX.x:
				var p := (Vector2(x + 0.5, y + 0.5) / Vector2(SHADOW_TEX) - half).abs() / half  # 0 centre .. 1 edge
				var fall := Vector2(maxf(p.x - 0.45, 0.0) / 0.55, maxf(p.y - 0.7, 0.0) / 0.3).length()
				img.set_pixel(x, y, Color(0, 0, 0, pow(clampf(1.0 - fall, 0.0, 1.0), 1.6)))
		_shadow_mat = StandardMaterial3D.new()
		_shadow_mat.resource_name = "car_contact_shadow"
		_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shadow_mat.albedo_texture = ImageTexture.create_from_image(img)
		_shadow_mat.albedo_color = Color(1, 1, 1, RULES.shadow_alpha)
		_shadow_mat.render_priority = -1
	return _shadow_mat

func _place_exhaust_fx() -> void:
	var tips := exhaust_points()
	if _backfire == null or tips.is_empty():
		return
	var pts := PackedVector3Array()
	for t in tips:
		pts.append(t.position)
	_backfire.position = Vector3.ZERO
	_backfire.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	_backfire.emission_points = pts

# ---------------------------------------------------------------- every tick

func target_basis() -> Basis:
	return (_kart as RedlineCar).body_basis() if _kart is RedlineCar else super.target_basis()

## Weight transfer: the body rolls out of the corner, squats under power, dives under braking.
func _lean(delta: float) -> void:
	var car := _kart as RedlineCar
	if car == null or _chassis == null:
		return
	var side_g := car.yaw_rate * car.get_speed() / G  # + = pushed to the right (turning left)
	var long_g := car.accel_long / G
	var roll := clampf(-side_g * RULES.roll_per_g, -RULES.roll_max, RULES.roll_max)
	var pitch := clampf(long_g * RULES.pitch_per_g, -RULES.pitch_max, RULES.pitch_max)
	var w := minf(1.0, RULES.lean_rate * delta)
	_chassis.rotation.z = lerpf(_chassis.rotation.z, roll, w)
	_chassis.rotation.x = lerpf(_chassis.rotation.x, pitch, w)
	_chassis.position.y = lerpf(_chassis.position.y, -minf(absf(side_g), 1.5) * RULES.heave_per_g, w)

## A trick turns everything you see of the car about its middle.
func _tumble(delta: float) -> void:
	var car := _kart as RedlineCar
	if car == null:
		return
	if car.is_wrecked():
		_flip_axis = Vector3(0.35, 0.5 * car.stunt_dir, 0.8 * -car.stunt_dir).normalized()
		_flip = car.wreck_time * RedlineCar.HANDLING.wreck_turn
	elif car.stunt != 0:
		_flip = car.stunt_angle()
	elif _flip != 0.0:  # the last few degrees, if it touched down early
		_flip = wrapf(_flip, -PI, PI) * exp(-RULES.flip_settle * delta)
		_flip = 0.0 if absf(_flip) < 0.002 else _flip
	if car.stunt != 0:
		_flip_axis = Vector3.FORWARD if car.stunt == RedlineCar.STUNT_ROLL else Vector3.DOWN
	var b := Basis(_flip_axis, _flip)
	var mid := Vector3(0.0, _box.get_center().y, 0.0)
	_body.transform = Transform3D(b, mid - b * mid)

## The roof's direction as shown (tests).
func shown_up() -> Vector3:
	return _body.global_basis.y.normalized()

# ---------------------------------------------------------------- marks of the race

func _on_wall_hit(speed: float) -> void:
	var way := (_kart as RedlineCar).hit_way() * global_basis.orthonormalized()  # into the car's own space
	wear.hit(_edge_towards(way), speed)
	wear.scrape(signf(way.x), speed * RULES.scrape_hit)

func _on_car_hit(other: RedlineCar, speed: float) -> void:
	if other == null:  # an ordinary car: nose first
		wear.hit(_edge_towards(Vector3.FORWARD), speed)
	else:
		var way := (other.get_kart_position() - _kart.get_kart_position()) * global_basis.orthonormalized()
		wear.hit(_edge_towards(way.normalized(), true), speed)
		if absf(way.x) > absf(way.z) * 0.5:
			wear.scrape(signf(way.x), speed * RULES.scrape_hit)

func _on_wrecked() -> void:
	_was_wrecked = true
	var out := (_kart as RedlineCar).stunt_dir
	for way: Vector3 in [Vector3(out, 0, -1), Vector3(-out, 0, -1), Vector3(out, 0, 1)]:
		wear.hit(_edge_towards(way.normalized()), RULES.wreck_speed)

## The point of the body that meets something lying `way` (own space). Sliding along a wall it is the front
## corner; `flat`: another car, which leans on the whole side.
func _edge_towards(way: Vector3, flat: bool = false) -> Vector3:
	var half := _box.size * 0.5
	var mid := _box.get_center()
	var z := signf(way.z) if absf(way.z) > 0.05 and not flat else clampf(way.z * 1.6, -1.0, 1.0)
	var x := clampf(way.x * 1.6, -1.0, 1.0)
	return Vector3(mid.x + x * half.x, RULES.dent_height, mid.z + z * half.z * (1.0 - 0.12 * absf(x)))

## Under a roof the lacquer mirrors concrete, not the sky. RedlineFx knows the road and says so every frame.
func shelter(covered: bool, delta: float) -> void:
	var to := move_toward(_roof, 1.0 if covered else 0.0, RULES.roof_rate * delta)
	if to == _roof and _roof_told:
		return
	_roof = to
	_roof_told = true
	for mi in _skin:
		mi.set_instance_shader_parameter(&"roof", _roof)

func _weather(car: RedlineCar, speed: float, delta: float) -> void:
	if _was_wrecked and not car.is_wrecked():  # set back on the road: a straight car
		_was_wrecked = false
		wear.clear()
	if car.grounded:
		wear.drive(speed * delta, car.wet)
		if car.wall_side != 0.0:
			wear.scrape(car.wall_side, speed * delta * RULES.scrape_metre)
	wear.show_on(_skin)

func _animate_wheels(delta: float) -> void:
	_lean(delta)
	_tumble(delta)
	var car := _kart as RedlineCar
	var speed := _kart.get_speed()
	if car != null and not preview_only:
		_weather(car, speed, delta)
	var slip_speed := car.wheelspin * RULES.burnout_speed if car != null else 0.0
	_travel = fposmod(_travel + speed * delta, RULES.travel_wrap)
	_bodies[0].set_instance_shader_parameter(&"travel", _travel)
	_turn.y = wrapf(_turn.y - (speed + (slip_speed if spec.drive != "RWD" else 0.0)) / _radii[0] * delta, -PI, PI)
	_turn.z = wrapf(_turn.z - (speed + (slip_speed if spec.drive != "FWD" else 0.0)) / _radii[2] * delta, -PI, PI)
	_steer_shown = lerpf(_steer_shown, _kart.get_input().steer, minf(1.0, RULES.steer_rate * delta))
	_turn.x = -_steer_shown * deg_to_rad(RULES.steer_deg)
	pose_wheels(_turn)

func _update_lights(delta: float) -> void:
	super._update_lights(delta)
	var car := _kart as RedlineCar
	if car != null and car.braking > 0.1 and not car.disabled:
		_brake_left = BRAKE_HOLD
		set_braking(true)

# ---------------------------------------------------------------- graphics presets, level of detail

func _on_graphics(p: GraphicsPreset) -> void:
	if p == null or _body == null:
		return
	if _headlight != null:
		_headlight.shadow_enabled = false
		_headlight.visible = is_local and not _ghost and not preview_only
	if _shadow != null:
		_shadow.visible = p.blob_shadows
	if _halo != null:
		_halo.out = _ghost
	_apply_far_distance(p)

## Your own car and the showroom's are always in full detail; rivals switch by distance (visibility
## ranges: the renderer does it, no script per frame). Each piece hands over to the coarser one it names
## as its parent: exactly one of the two shows, also when a car appears right at the switch.
func _apply_far_distance(p: GraphicsPreset) -> void:
	var reach := p.car_lod_distance * scale.x  # a smaller car looks this much further away
	var on := not is_local and not preview_only and reach > 0.0 and _bodies[1] != null and _bodies[2] != null
	var d1 := reach * RULES.lod1_share if on else 0.0
	var d2 := reach * RULES.lod2_share if on else 0.0
	_range(_bodies[0], 0.0, d1, _bodies[1])
	for i in [1, 2]:
		if _bodies[i] != null:
			_bodies[i].visible = on
	if on:
		_range(_bodies[1], d1, d2, _bodies[2])
		_range(_bodies[2], d2, 0.0)
	var dw := d1 * RULES.wheel_share
	_range(_wheel_meshes[0], 0.0, dw, _wheel_meshes[1])
	_wheel_meshes[1].visible = on
	if on:
		_range(_wheel_meshes[1], dw, d2, _bodies[2])
		_range(_far_caster, 0.0, d2, _bodies[2])
	for u in _ups:
		_range(u, 0.0, d2 if _seen_far(u) else d1, _bodies[2] if _seen_far(u) else _bodies[1])
	for c in _casters:
		c.visible = not on
	if _far_caster != null:
		_far_caster.visible = on
	var own_shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for mi: MeshInstance3D in [_bodies[1], _wheel_meshes[1]] + _ups:
		if mi != null:
			mi.cast_shadow = own_shadow

## Wings change the silhouette, so they stay to the end of LOD1; the small parts go with full detail.
static func _seen_far(u: MeshInstance3D) -> bool:
	return u.get_aabb().size.y > RULES.far_part_height

## `next` takes over at `to`: it starts to show up to a margin later, so this one lasts longer than that.
static func _range(mi: GeometryInstance3D, from: float, to: float, next: GeometryInstance3D = null) -> void:
	if mi == null:
		return
	mi.visibility_range_begin = from
	mi.visibility_range_end = to + RULES.lod_margin * 2.0 if to > 0.0 else 0.0
	mi.visibility_range_begin_margin = RULES.lod_margin if from > 0.0 else 0.0
	mi.visibility_parent = mi.get_path_to(next) if next != null and to > 0.0 else NodePath()
