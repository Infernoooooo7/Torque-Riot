extends RefCounted
## Neon City: the fight is on a skyscraper rooftop at night in the rain. Wet asphalt roof, concrete
## parapet walls topped with neon strips, rooftop AC units as cover, antenna masts with blinking aircraft
## lights on the corners. All round: the city (src/arena/city/neon_city_yard.gd), sweeping
## searchlights, drones and air taxis. Shifts: DOWNPOUR, SMOG, FALLING SIGN, POWER CUT (city goes dark).

const SEED := 103
const CITY := preload("res://src/arena/city/neon_city_yard.gd")
const SEARCHLIGHTS := 3
const BEAM := preload("res://src/shaders/light_shaft.gdshader")
const BEAM_H := 260.0  ## m
const BEAM_COLOR := Color(0.62, 0.76, 1.0)
const BEAM_GAIN := 0.32
const BEAM_STREAKS := 0.08
const DRONES := 3
const RAIN := 240
const NEON_COLORS: Array[Color] = [Color(1.0, 0.15, 0.6), Color(0.1, 0.9, 1.0), Color(0.75, 0.3, 1.0), Color(1.0, 0.55, 0.1)]
const POWER_CUT := 0.08  ## share of light left on during a power cut

static func dress(arena: GreyboxArena, theme: MapTheme) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var half := arena.tiles * arena.tile_size * 0.5
	ThemeKit.reskin(arena, "Wall", ThemeKit.pbr("concrete_block_wall", 0.35, Color(0.6, 0.6, 0.65), 0.85))
	ThemeKit.reskin(arena, "Ramp", ThemeKit.pbr("asphalt_02", 0.4, Color(0.5, 0.5, 0.55), 0.5))
	var lit: Array = []  # [material, property, full value] dimmed by a power cut
	lit.append_array(_wall_neon(arena))
	for b in ThemeKit.bodies(arena, "Container"):
		_hvac(b, rng)
	for b in ThemeKit.bodies(arena, "FloodPole"):
		lit.append_array(_antenna(b))
	var city := CITY.new()  # 2.1: REDLINE's towers, signs and wet ground
	var frame := YardFrame.new(arena, theme as RedlineWorldLook, city)
	var out := city.raise(frame)
	_searchlights(arena, half, rng)
	_drones(arena, half, rng)
	_city_rain(arena)
	arena.floodlights_changed.connect(func(on: bool) -> void:
		for e: Array in lit:
			(e[0] as Material).set(e[1], float(e[2]) * (1.0 if on else POWER_CUT)))
	Audio.play_ambience(SfxSynth.ambience())
	return out

## A neon strip along the top of every parapet wall (magenta and cyan alternating).
static func _wall_neon(arena: GreyboxArena) -> Array:
	var out: Array = []
	var mats: Array[StandardMaterial3D] = [ThemeKit.flat(NEON_COLORS[0], 0.3, 0.0, 3.0),
		ThemeKit.flat(NEON_COLORS[1], 0.3, 0.0, 3.0)]
	for m in mats:
		out.append([m, "emission_energy_multiplier", 3.0])
	var i := 0
	for b in ThemeKit.bodies(arena, "Wall"):
		var parts: Array = []  # one merged mesh per wall body, colours alternating per box
		for c in b.get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
				var size := ((c as CollisionShape3D).shape as BoxShape3D).size
				parts.append([ThemeKit.box(Vector3(size.x + 0.02, 0.08, size.z + 0.02)),
					(c as CollisionShape3D).transform * ThemeKit.xf(Vector3(0, size.y * 0.5 - 0.15, 0)), mats[i % 2]])
				i += 1
		if parts.is_empty():
			continue
		var strip := MeshInstance3D.new()
		strip.name = "WallNeon"
		strip.mesh = ThemeKit.compose(parts)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.add_child(strip)
	return out

## Cover box → a rooftop air-conditioning unit: grey casing, grilles, two big fans that spin.
static func _hvac(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var casing := Color(0.34, 0.36, 0.41, 0.5)
	var dark := Color(0.05, 0.055, 0.07, 0.6)
	var glow := Color(NEON_COLORS[rng.randi() % 2], 0.3)
	var grille := ThemeKit.flat(Color(0.12, 0.12, 0.13), 0.6, 0.5)
	var parts: Array = [[RedlineKit.box(size * Vector3(0.98, 0.94, 0.96)), Transform3D(), casing, 0.0, 0.4]]
	for z: float in [-1.0, 1.0]:
		for k in 4:
			var x := -size.x * 0.375 + k * size.x * 0.25
			parts.append([RedlineKit.box(Vector3(size.x * 0.21, size.y * 0.62, 0.05)), RedlineKit.at(x, 0.12, z * size.z * 0.48), dark])
			for y in 6:
				parts.append([RedlineKit.box(Vector3(size.x * 0.2, 0.05, 0.09)), RedlineKit.at(x, -0.52 + y * 0.25, z * size.z * 0.49), casing, 0.0, 0.4])
		parts.append([RedlineKit.box(Vector3(size.x * 0.96, 0.07, 0.06)), RedlineKit.at(0, -size.y * 0.36, z * size.z * 0.49), glow, 2.6])
	for x: float in [-1.0, 1.0]:
		parts.append([RedlineKit.box(Vector3(0.05, 0.9, size.z * 0.6)), RedlineKit.at(x * size.x * 0.49, 0.2, 0), Color(0.75, 0.5, 0.06, 0.5)])
	for s: float in [-1.0, 1.0]:
		parts.append([RedlineKit.tube(size.z * 0.42, size.z * 0.42, 0.12, 16), RedlineKit.at(s * size.x * 0.25, size.y * 0.47, 0), dark])
	var mi := MeshInstance3D.new()
	mi.name = "HVAC"
	mi.mesh = RedlineKit.build(parts)
	body.add_child(mi)
	for s in [-1.0, 1.0]:
		var fan := MeshInstance3D.new()
		fan.mesh = ThemeKit.compose([[ThemeKit.box(Vector3(size.z * 0.7, 0.03, 0.14)), ThemeKit.xf(Vector3.ZERO), grille],
			[ThemeKit.box(Vector3(0.14, 0.03, size.z * 0.7)), ThemeKit.xf(Vector3.ZERO), grille]])
		fan.position = Vector3(s * size.x * 0.25, size.y * 0.5 + 0.03, 0)
		body.add_child(fan)
		var tw := fan.create_tween().set_loops()
		tw.tween_property(fan, "rotation:y", TAU, rng.randf_range(0.5, 0.8)).as_relative()

## Corner pillar → a lattice antenna mast with a blinking red aircraft light on top.
static func _antenna(body: StaticBody3D) -> Array:
	var size := ThemeKit.hide_box(body)
	var steel := ThemeKit.flat(Color(0.35, 0.36, 0.4), 0.4, 0.8)
	var parts: Array = [[ThemeKit.cone(0.35, 0.1, size.y + 6.0, 4), ThemeKit.xf(Vector3(0, 3.0, 0)), steel]]
	for k in 5:
		parts.append([ThemeKit.box(Vector3(1.4 - k * 0.2, 0.06, 0.06)), ThemeKit.xf(Vector3(0, -size.y * 0.3 + k * 2.5, 0)), steel])
	var mi := MeshInstance3D.new()
	mi.name = "Antenna"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)
	var red := ThemeKit.flat(Color(1.0, 0.1, 0.05), 0.3, 0.0, 5.0)
	var beacon := MeshInstance3D.new()
	beacon.mesh = ThemeKit.sphere(0.25)
	beacon.material_override = red
	beacon.position.y = size.y * 0.5 + 6.2
	body.add_child(beacon)
	var tw := beacon.create_tween().set_loops()
	tw.tween_property(beacon, "visible", false, 0.8)
	tw.tween_property(beacon, "visible", true, 0.4)
	return [[red, "emission_energy_multiplier", 5.0]]

## Searchlight beams sweeping the sky.
static func _searchlights(arena: GreyboxArena, half: float, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "Searchlights"
	arena.add_child(root)
	var m := ShaderMaterial.new()
	m.shader = BEAM
	for u: Array in [[&"tint", BEAM_COLOR], [&"gain", BEAM_GAIN], [&"height", BEAM_H], [&"lamp", 1.0], [&"streaky", BEAM_STREAKS]]:
		m.set_shader_parameter(u[0], u[1])
	var cone := ThemeKit.cone(0.8, 9.0, BEAM_H, 20)
	cone.cap_top = false
	cone.cap_bottom = false
	for i in SEARCHLIGHTS:
		var pivot := Node3D.new()
		var a := TAU * float(i) / SEARCHLIGHTS + 0.4
		pivot.position = Vector3(cos(a), 0, sin(a)) * (half + 90.0) + Vector3(0, -10.0, 0)
		root.add_child(pivot)
		var beam := MeshInstance3D.new()
		beam.mesh = cone
		beam.material_override = m
		beam.position.y = BEAM_H * 0.5
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(beam)
		arena._cones.append(beam)  # additive sky beams: preset light_cones; a power cut kills them too
		pivot.rotation_degrees = Vector3(rng.randf_range(15, 30), 0, 0)
		var tw := pivot.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		tw.tween_property(pivot, "rotation:z", deg_to_rad(25.0), rng.randf_range(5.0, 8.0)).from(deg_to_rad(-25.0))
		tw.tween_property(pivot, "rotation:z", deg_to_rad(-25.0), rng.randf_range(5.0, 8.0))

## Drones / air taxis circling between the towers with blinking nav lights.
static func _drones(arena: GreyboxArena, half: float, rng: RandomNumberGenerator) -> void:
	var life := Node3D.new()
	life.name = "AirTraffic"
	arena.add_child(life)
	for i in DRONES:
		var d := Node3D.new()
		d.name = "Drone%d" % i
		var body := MeshInstance3D.new()
		body.mesh = ThemeKit.compose([[ThemeKit.box(Vector3(1.6, 0.5, 3.0)), ThemeKit.xf(Vector3.ZERO), ThemeKit.flat(Color(0.15, 0.16, 0.2), 0.3, 0.7)],
			[ThemeKit.sphere(0.18), ThemeKit.xf(Vector3(-0.9, 0, 0)), ThemeKit.flat(Color(1, 0.1, 0.1), 0.3, 0.0, 5.0)],
			[ThemeKit.sphere(0.18), ThemeKit.xf(Vector3(0.9, 0, 0)), ThemeKit.flat(Color(0.1, 1, 0.3), 0.3, 0.0, 5.0)],
			[ThemeKit.box(Vector3(1.2, 0.1, 0.1)), ThemeKit.xf(Vector3(0, 0, -1.6)), ThemeKit.flat(Color(0.9, 0.95, 1.0), 0.3, 0.0, 4.0)]])
		d.add_child(body)
		ThemeKit.orbit(life, d, Vector3(rng.randf_range(-20, 20), 0, rng.randf_range(-20, 20)), half + rng.randf_range(25.0, 60.0),
			rng.randf_range(14.0, 35.0), rng.randf_range(25.0, 40.0) * (1.0 if i % 2 == 0 else -1.0), rng.randf() * TAU, 1.5)

## Light rain all match (the DOWNPOUR shift adds the heavy shared rain on top).
static func _city_rain(arena: GreyboxArena) -> void:
	var p := CPUParticles3D.new()
	p.name = "CityRain"
	p.amount = ThemeKit.particles(RAIN)
	p.lifetime = 1.2
	p.preprocess = 1.2
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(40, 1, 40)
	p.direction = Vector3(0.08, -1, 0)
	p.spread = 3.0
	p.initial_velocity_min = 18.0
	p.initial_velocity_max = 22.0
	p.gravity = Vector3.ZERO
	p.position.y = 18.0
	var q := QuadMesh.new()
	q.size = Vector2(0.02, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.albedo_color = Color(0.7, 0.8, 1.0, 0.3)
	q.material = m
	p.mesh = q
	p.emitting = true
	arena.add_child(p)
