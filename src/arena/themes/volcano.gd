extends RefCounted
## Volcano Core: a black-rock fighting ring inside a moat of flowing lava, under a smoking volcano.
## Cracked burned-ground floor with faint glowing veins, dark basalt walls, cover made of basalt
## columns with glowing seams, steaming vents on the corners, boulders, ash always falling, embers
## rising off the moat, and lava bombs arcing out of the crater. Weather shift = ASHFALL.

const SEED := 97
const ROCKS := 36
const VEINS := 28
const VEIN_MAX_HALF := 3.0  ## half the longest lava vein (5 m), rounded up
const ASH := 220
const EMBERS := 120
const BOMBS := 3
const VOLCANO_POS := Vector3(-50, 0, -150)
const VOLCANO_SIZE := Vector2(80.0, 95.0)  ## base radius, height
const LAVA_RIVERS := 6
const MOAT_WIDTH := 16.0
## The country round it, built with REDLINE's tools (2.1; see WildYard).
const WILD := {"floor": "burned_ground_01", "floor_set": {"uv_scale": 0.22, "bump": 1.0},
	"land": "burned_ground_01", "rock": "dark_rock_02", "land_set": {"ground_a": Color(0.6, 0.5, 0.48), "ground_b": Color(0.42, 0.36, 0.36), "ground_gain": 1.1, "rock_tint": Color(0.8, 0.62, 0.56), "rock_gain": 1.2},
	"clear": 46.0, "rise": 0.12, "lumps": 60.0, "lump_every": 120.0,
	"ranges": [[420.0, 1100.0, -20.0, 480.0, 12]]}

static func dress(arena: GreyboxArena, theme: MapTheme) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var half := arena.tiles * arena.tile_size * 0.5
	var basalt := ThemeKit.pbr("dark_rock_02", 0.4, Color(0.55, 0.5, 0.5), 0.9)
	ThemeKit.reskin(arena, "Wall", basalt)
	ThemeKit.reskin(arena, "Ramp", ThemeKit.pbr("dark_rock_02", 0.5, Color(0.6, 0.55, 0.52), 0.9))
	for b in ThemeKit.bodies(arena, "Container"):
		_basalt_columns(b, rng)
	for b in ThemeKit.bodies(arena, "FloodPole"):
		_vent(b, rng)
	var wild := WildYard.new()
	var out := wild.raise(YardFrame.new(arena, theme as RedlineWorldLook, wild), WILD)
	_veins(arena, half, rng)
	var moat_r := half * sqrt(2.0) + 3.0
	_moat(arena, moat_r)
	_rocks(arena, moat_r + MOAT_WIDTH, rng, wild)
	_volcano(arena)
	_ash(arena)
	_embers(arena, moat_r)
	_bombs(arena, moat_r, rng)
	# Ashfall shift: thick grey ash driven on the wind (the shift also thickens the haze).
	ThemeKit.weather(arena, Vector2(0.12, 0.12), Color(0.55, 0.52, 0.5, 0.9), 9.0, 25.0, BaseMaterial3D.BILLBOARD_ENABLED)
	arena._rain.direction = Vector3(0.6, -1.0, 0.2)
	Audio.play_ambience(SfxSynth.volcano_ambience())
	return out

## Cover box → a cluster of hexagonal basalt columns with glowing seams at their feet.
static func _basalt_columns(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var rock := ThemeKit.pbr("dark_rock_02", 0.9, Color(0.45, 0.42, 0.42), 0.85)
	var seam := ThemeKit.flat(Color(1.0, 0.4, 0.05), 0.5, 0.0, 2.5)
	var parts: Array = []
	var cols := 5
	var w := size.x / cols
	for c in cols:
		for r in 2:
			var h := size.y * rng.randf_range(0.8, 1.15)
			var pos := Vector3(-size.x * 0.5 + w * (c + 0.5), -size.y * 0.5 + h * 0.5, (r - 0.5) * size.z * 0.5)
			parts.append([ThemeKit.cone(w * 0.55, w * 0.55, h, 6), ThemeKit.xf(pos, Vector3(0, rng.randf() * 60.0, 0)), rock])
	parts.append([ThemeKit.box(Vector3(size.x + 0.1, 0.06, size.z + 0.1)), ThemeKit.xf(Vector3(0, -size.y * 0.5 + 0.03, 0)), seam])
	var mi := MeshInstance3D.new()
	mi.name = "Basalt"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)

## Corner pillar → a steaming vent: a rock chimney with a glowing throat and a smoke plume.
static func _vent(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var rock := ThemeKit.pbr("dark_rock_02", 0.6, Color(0.5, 0.45, 0.42), 0.9)
	var mi := MeshInstance3D.new()
	mi.name = "Vent"
	mi.mesh = ThemeKit.compose([[ThemeKit.cone(1.6, 0.7, size.y, 9), ThemeKit.xf(Vector3.ZERO), rock],
		[ThemeKit.cone(0.6, 0.6, 0.1, 9), ThemeKit.xf(Vector3(0, size.y * 0.5, 0)), ThemeKit.flat(Color(1.0, 0.5, 0.1), 0.4, 0.0, 4.0)]])
	body.add_child(mi)
	var smoke := _puffs("VentSmoke", 16, 3.0, Color(0.35, 0.33, 0.32, 0.45), Vector2(1.2, 3.0), 1.5, 2.5)
	smoke.position.y = size.y * 0.5 + 0.3
	smoke.direction = Vector3(rng.randf_range(-0.2, 0.2), 1, 0)
	body.add_child(smoke)

## Faint glowing cracks in the rock floor (looks only: the ground is safe to drive).
static func _veins(arena: GreyboxArena, half: float, rng: RandomNumberGenerator) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.orientation = PlaneMesh.FACE_Y
	q.material = ThemeKit.flat(Color(1.0, 0.35, 0.05), 0.6, 0.0, 1.6)
	var xs: Array = []
	for i in VEINS:
		var p := Vector3(rng.randf_range(-half + 3, half - 3), 0.015, rng.randf_range(-half + 3, half - 3))
		if arena.keeps_clear(p, VEIN_MAX_HALF):
			continue  # race road
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 180.0, 0), Vector3(0.09, 1, rng.randf_range(2.0, 5.0))))
	ThemeKit.scatter(arena, "LavaVeins", q, xs)

## The lava moat: a wide flat ring of flowing lava just outside the yard's corners.
static func _moat(arena: GreyboxArena, r: float) -> void:
	var t := TorusMesh.new()
	t.inner_radius = r
	t.outer_radius = r + MOAT_WIDTH
	t.rings = 72
	t.ring_segments = 6
	var m := ShaderMaterial.new()
	m.shader = load("res://src/shaders/lava.gdshader")
	t.material = m
	var mi := MeshInstance3D.new()
	mi.name = "LavaMoat"
	mi.mesh = t
	mi.scale = Vector3(1, 0.06, 1)
	mi.position.y = -0.3
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(mi)

static func _rocks(arena: GreyboxArena, r_min: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var boulder := ThemeKit.sphere(1.0, 1.4, 6)
	boulder.rings = 4
	boulder.material = ThemeKit.pbr("dark_rock_02", 0.6, Color(0.45, 0.42, 0.42), 0.9)
	var xs: Array = []
	for p in ThemeKit.ring(ROCKS, r_min, r_min + 40.0, rng):
		xs.append(ThemeKit.xf(p, Vector3(rng.randf() * 40.0, rng.randf() * 360.0, rng.randf() * 40.0),
			Vector3(rng.randf_range(1.5, 5.0), rng.randf_range(1.0, 3.5), rng.randf_range(1.5, 5.0))))
	ThemeKit.scatter(arena, "VolcanoRocks", boulder, wild.settle(xs))

## The volcano on the horizon: a rock cone, a glowing crater and a smoke column.
static func _volcano(arena: GreyboxArena) -> void:
	var rock := ThemeKit.pbr("dark_rock_02", 0.04, Color(0.4, 0.37, 0.36), 0.95)
	var glow := ThemeKit.flat(Color(1.0, 0.4, 0.05), 0.5, 0.0, 5.0)
	var mi := MeshInstance3D.new()
	mi.name = "Volcano"
	mi.mesh = ThemeKit.compose([[ThemeKit.cone(VOLCANO_SIZE.x, VOLCANO_SIZE.x * 0.18, VOLCANO_SIZE.y, 24), ThemeKit.xf(Vector3(0, VOLCANO_SIZE.y * 0.5, 0)), rock],
		[ThemeKit.cone(VOLCANO_SIZE.x * 0.16, VOLCANO_SIZE.x * 0.16, 0.6, 24), ThemeKit.xf(Vector3(0, VOLCANO_SIZE.y + 0.1, 0)), glow]])
	mi.position = VOLCANO_POS
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(mi)
	# Lava rivers running down the slopes from the crater rim (flowing lava shader).
	var lava := ShaderMaterial.new()
	lava.shader = load("res://src/shaders/lava.gdshader")
	var top_r := VOLCANO_SIZE.x * 0.18
	var run := Vector2(VOLCANO_SIZE.x - top_r, VOLCANO_SIZE.y)
	var tilt := atan2(run.x, run.y)
	var rivers: Array = []
	for k in LAVA_RIVERS:
		var yaw := TAU * (float(k) + 0.3 * sin(k * 7.0)) / LAVA_RIVERS
		var mid_r := top_r + run.x * 0.5
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.0) * Basis(Vector3.FORWARD, -tilt)
		var pos := Vector3(cos(yaw) * mid_r, VOLCANO_SIZE.y * 0.5, -sin(yaw) * mid_r)
		b = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt)
		rivers.append([ThemeKit.box(Vector3(4.0, run.length() + 2.0, 0.6)), Transform3D(b, pos), lava])
	var rv := MeshInstance3D.new()
	rv.name = "LavaRivers"
	rv.mesh = ThemeKit.compose(rivers)
	rv.position = VOLCANO_POS
	rv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(rv)
	var plume := _puffs("Plume", 40, 9.0, Color(0.22, 0.2, 0.2, 0.6), Vector2(14.0, 30.0), 5.0, 9.0)
	plume.position = VOLCANO_POS + Vector3(0, VOLCANO_SIZE.y + 2.0, 0)
	plume.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	plume.emission_sphere_radius = VOLCANO_SIZE.x * 0.12
	arena.add_child(plume)

## Ash drifting down all match.
static func _ash(arena: GreyboxArena) -> void:
	var p := _puffs("AshFall", ASH, 7.0, Color(0.6, 0.58, 0.56, 0.8), Vector2(0.07, 0.07), 1.0, 2.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(40, 1, 40)
	p.direction = Vector3(0.3, -1, 0.1)
	p.position.y = 16.0
	p.gravity = Vector3.ZERO
	arena.add_child(p)

## Embers rising off the moat.
static func _embers(arena: GreyboxArena, r: float) -> void:
	var p := _puffs("Embers", EMBERS, 3.5, Color(1.0, 0.5, 0.1, 1.0), Vector2(0.12, 0.12), 1.5, 3.5)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = r + MOAT_WIDTH
	p.emission_ring_inner_radius = r
	p.emission_ring_height = 0.2
	(p.mesh.material as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	arena.add_child(p)

## Lava bombs: glowing rocks lobbed from the crater, landing in the moat and the fields beyond.
static func _bombs(arena: GreyboxArena, moat_r: float, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "LavaBombs"
	arena.add_child(root)
	var crater := VOLCANO_POS + Vector3(0, VOLCANO_SIZE.y, 0)
	for i in BOMBS:
		var bomb := MeshInstance3D.new()
		bomb.mesh = ThemeKit.sphere(1.1)
		bomb.material_override = ThemeKit.flat(Color(1.0, 0.45, 0.08), 0.5, 0.0, 6.0)
		bomb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bomb)
		var trail := _puffs("Trail", 18, 1.2, Color(0.3, 0.28, 0.27, 0.5), Vector2(1.0, 2.0), 0.3, 0.6)
		trail.local_coords = false
		bomb.add_child(trail)
		var a := rng.randf() * TAU
		var land := ThemeKit.outside(Vector3(cos(a), 0, sin(a)) * (moat_r + rng.randf_range(0.0, 30.0)), moat_r)
		var flight := rng.randf_range(5.0, 7.0)
		var tw := bomb.create_tween().set_loops()
		tw.tween_interval(rng.randf_range(1.0, 6.0))
		tw.tween_method(func(t: float) -> void:
			bomb.position = crater.lerp(land, t) + Vector3.UP * sin(t * PI) * 60.0, 0.0, 1.0, flight)

static func _puffs(node_name: String, amount: int, life: float, color: Color, size: Vector2, v_min: float, v_max: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = node_name
	p.amount = ThemeKit.particles(amount)
	p.lifetime = life
	p.preprocess = life
	p.direction = Vector3.UP
	p.spread = 15.0
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 1.0
	p.scale_amount_max = size.y / maxf(size.x, 0.001)
	var q := QuadMesh.new()
	q.size = Vector2(size.x, size.x)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = HarborLife._puff_texture()
	m.albedo_color = color
	q.material = m
	p.mesh = q
	p.emitting = true
	return p
