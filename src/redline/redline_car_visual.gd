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

var spec: RedlineCarSpec
var levels: Dictionary = {}
var _paint: ShaderMaterial
var _chassis: Node3D  ## everything that leans on the springs: body, upgrades, lamps, markers
var _bodies: Array[MeshInstance3D] = [null, null, null]  ## LOD0..2
var _wheel_nodes: Array[Node3D] = []
var _brakes: Array[MeshInstance3D] = []
var _radii: PackedFloat32Array = []
var _ups: Array[MeshInstance3D] = []
var _rims: Array = []  ## [MeshInstance3D, surface]
var _calipers: Array = []
var _rim_stock: Color = Color(0.1, 0.1, 0.11)
var _shadow: MeshInstance3D
var _steer_shown: float = 0.0
var _box: AABB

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
	set_paint(Color.html(str(d["paint"])))
	set_upgrades(d["levels"])

func body_color() -> Color:
	return _paint.get_shader_parameter(&"paint") if _paint != null else BODY_COLOR

func set_body_color(c: Color) -> void:
	set_paint(c)

func set_paint(c: Color) -> void:
	RedlineMaterials.set_paint(_paint, c)

## Levels you can see: "Up_Aero3" shows from aero level 3; tyres change the rims, brakes the calipers.
func set_upgrades(p_levels: Dictionary) -> void:
	levels = RedlineUpgrades.sanitize(p_levels)
	for mi in _ups:
		var n := String(mi.name).trim_prefix(UPGRADE_PREFIX)
		var path := n.rstrip("0123456789")
		mi.visible = int(levels.get(path.to_lower(), 0)) >= int(n.trim_prefix(path))
	_colour(_rims, RedlineMaterials.rim(_step_color(int(levels.get("tyres", 0)), RULES.rim_levels, RULES.rim_colors, _rim_stock)))
	_colour(_calipers, RedlineMaterials.caliper(_step_color(int(levels.get("brakes", 0)), RULES.caliper_levels, RULES.caliper_colors, RULES.caliper_stock)))

static func _step_color(level: int, steps: Array[int], colors: Array[Color], stock: Color) -> Color:
	var c := stock
	for i in steps.size():
		if level >= steps[i]:
			c = colors[i]
	return c

static func _colour(surfaces: Array, m: Material) -> void:
	for s: Array in surfaces:
		(s[0] as MeshInstance3D).set_surface_override_material(int(s[1]), m)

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

func _tail_look() -> Material:
	return RedlineMaterials.shared("light_brake" if braking else "light_tail")

func set_braking(on: bool) -> void:
	if on == braking:
		return
	braking = on
	for t: Array in _tail_surfaces:
		(t[0] as MeshInstance3D).set_surface_override_material(int(t[1]), _tail_look())

func paint_material() -> Material:
	return _paint

func shown_upgrades() -> int:
	return _ups.reduce(func(n: int, mi: MeshInstance3D) -> int: return n + int(mi.visible), 0)

## How far wheel `i` (front-left, front-right, rear-left, rear-right) has turned.
func wheel_basis(i: int) -> Basis:
	return _wheels[i].basis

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
	for list: Array in [_wheels, _front_pivots, _wheel_nodes, _brakes, _ups, _rims, _calipers, _tail_surfaces]:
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
	for w in WHEELS:
		_mount_wheel(w)
	_add_headlight()
	_add_shadow()
	set_upgrades(levels)
	_place_exhaust_fx()
	if _ghost:
		set_ghost_look(true)
	_on_graphics(GraphicsSettings.current)

func _dress(mi: MeshInstance3D) -> void:
	var far := mi.name == &"Body_LOD2"
	var mid := mi.name == &"Body_LOD1"
	if mi.name.begins_with(UPGRADE_PREFIX):
		_ups.append(mi)
	for i in mi.mesh.get_surface_count():
		var kind := RedlineMaterials.kind_of(mi.mesh, i)
		match kind:
			"paint":
				mi.set_surface_override_material(i, _paint)
			"light_tail":
				mi.set_surface_override_material(i, _tail_look())
				_tail_surfaces.append([mi, i])
			"rim":
				var own := mi.mesh.surface_get_material(i) as BaseMaterial3D
				_rim_stock = own.albedo_color if own != null else _rim_stock
				_rims.append([mi, i])
			"caliper":
				_calipers.append([mi, i])
			_:
				if far and kind == "trim":
					kind = "far"
				elif mid and kind == "glass":
					kind = "glass_far"
				mi.set_surface_override_material(i, RedlineMaterials.shared(kind))

## pivot (steers) -> spinner (rolls) -> wheel; the brake stays on the pivot.
func _mount_wheel(which: String) -> void:
	var wheel := _chassis.get_node_or_null("Wheel_" + which) as MeshInstance3D
	var brake := _chassis.get_node_or_null("Brake_" + which) as MeshInstance3D
	if wheel == null:
		return
	var pivot := Node3D.new()
	pivot.name = "Pivot_" + which
	pivot.position = wheel.position
	_body.add_child(pivot)
	var spinner := Node3D.new()
	pivot.add_child(spinner)
	for mi: MeshInstance3D in [wheel, brake]:
		if mi != null:
			_chassis.remove_child(mi)
			mi.position = Vector3.ZERO
	spinner.add_child(wheel)
	if brake != null:
		pivot.add_child(brake)
		_brakes.append(brake)
	_wheels.append(spinner)
	_wheel_nodes.append(wheel)
	_radii.append(wheel.get_aabb().size.y * 0.5)
	if which.begins_with("F"):
		_front_pivots.append(pivot)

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

## A soft dark patch on the road under the car: one blended quad, on every preset (the sun's shadow map is
## too coarse for the last few centimetres).
func _add_shadow() -> void:
	_shadow = MeshInstance3D.new()
	_shadow.name = "ContactShadow"
	var q := PlaneMesh.new()
	q.size = Vector2(_box.size.x, _box.size.z) + Vector2.ONE * RULES.shadow_grow * 2.0
	_shadow.mesh = q
	_shadow.position = Vector3(_box.get_center().x, 0.015, _box.get_center().z)
	_shadow.material_override = _shadow_material()
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(_shadow)

static var _shadow_mat: StandardMaterial3D
static func _shadow_material() -> StandardMaterial3D:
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
	_shadow.transparency = clampf(car.air_time / RULES.shadow_fade_air, 0.0, 1.0)

func _animate_wheels(delta: float) -> void:
	_lean(delta)
	var car := _kart as RedlineCar
	var speed := _kart.get_speed()
	for i in _wheels.size():
		var tread := speed
		if car != null and _driven(i):
			tread += car.wheelspin * RULES.burnout_speed
		_wheels[i].rotate_object_local(Vector3.RIGHT, -tread / _radii[i] * delta)
	_steer_shown = lerpf(_steer_shown, _kart.get_input().steer, minf(1.0, RULES.steer_rate * delta))
	for p in _front_pivots:
		p.rotation.y = -_steer_shown * deg_to_rad(RULES.steer_deg)

func _driven(i: int) -> bool:
	return spec.drive == "AWD" or (i < 2) == (spec.drive == "FWD")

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
	_apply_far_distance(p)

## Your own car and the showroom's are always in full detail; rivals switch by distance (visibility
## ranges: the renderer does it, no script per frame).
func _apply_far_distance(p: GraphicsPreset) -> void:
	var on := not is_local and not preview_only and p.car_lod_distance > 0.0 and _bodies[1] != null and _bodies[2] != null
	var d1 := p.car_lod_distance * RULES.lod1_share if on else 0.0
	var d2 := p.car_lod_distance * RULES.lod2_share if on else 0.0
	_range(_bodies[0], 0.0, d1)
	for i in [1, 2]:
		if _bodies[i] != null:
			_bodies[i].visible = on
	if on:
		_range(_bodies[1], d1, d2)
		_range(_bodies[2], d2, 0.0)
	for w: MeshInstance3D in _wheel_nodes:
		_range(w, 0.0, d2)
	for u in _ups:
		_range(u, 0.0, d2)
	for b in _brakes:
		_range(b, 0.0, d1)

static func _range(mi: GeometryInstance3D, from: float, to: float) -> void:
	if mi == null:
		return
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	mi.visibility_range_begin_margin = RULES.lod_margin if from > 0.0 else 0.0
	mi.visibility_range_end_margin = RULES.lod_margin if to > 0.0 else 0.0
