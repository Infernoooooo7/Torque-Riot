extends RefCounted
## Winter Zone: an arena cut into a frozen lake in the boreal north. Packed-snow floor with sheets of
## clear blue ice, walls of compacted snow, cover made of stacked ice blocks, snow-loaded spruces on the
## corners and a spruce forest all round, drifts, and wildlife: snowy owls gliding overhead, an arctic
## fox trotting the treeline and reindeer grazing. Snow always falls; the weather shift is a blizzard.

const SEED := 53
const TREE_COUNT := 54
const DRIFT_COUNT := 40
const ICE_PATCHES := 9
const ICE_MAX_RADIUS := 6.0  ## the largest ice sheet's half-length
const SNOWFALL := 260
## The country round it, built with REDLINE's tools (2.1; see WildYard).
const WILD := {"floor": "snow_02", "floor_set": {"uv_scale": 0.2, "bump": 0.8},
	"land": "aerial_grass_rock", "rock": "dark_rock_02", "land_set": {"ground_gain": 1.4, "rock_gain": 1.8, "rock_tint": Color(0.84, 0.92, 1.02), "snow_line": -30.0, "snow_soft": 12.0, "bands": 0.4},
	"clear": 27.0, "rise": 0.2, "lumps": 40.0, "lump_every": 160.0, "trees_set": {"gain": 1.3, "glow_through": 0.2, "snow": 0.75},
	"woods": [["fir_a", 330, 14.0, 250.0, 0.7, 1.4, Color(0.75, 0.9, 0.9)], ["fir_b", 260, 12.0, 220.0, 0.7, 1.4, Color(0.8, 0.95, 0.9)]],
	"ranges": [[430.0, 1100.0, -20.0, 520.0, 13], [1100.0, 2300.0, -60.0, 980.0, 4]], "range_set": {"ground_gain": 0.6, "rock_gain": 1.3, "snow_line": 60.0, "snow_soft": 90.0}}

static func dress(arena: GreyboxArena, theme: MapTheme) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var snow_wall := ThemeKit.pbr("snow_02", 0.4, Color(0.92, 0.95, 1.0), 0.8)
	ThemeKit.reskin(arena, "Wall", snow_wall)
	ThemeKit.reskin(arena, "Ramp", ThemeKit.pbr("snow_02", 0.5, Color(0.85, 0.9, 1.0), 0.6))
	var ice := _ice_material()
	for b in ThemeKit.bodies(arena, "Container"):
		_ice_block(b, ice, rng)
	for b in ThemeKit.bodies(arena, "FloodPole"):
		_snow_pine(b, rng)
	var half := arena.tiles * arena.tile_size * 0.5
	var wild := WildYard.new()
	var out := wild.raise(YardFrame.new(arena, theme as RedlineWorldLook, wild), WILD)
	_ice_sheets(arena, half, rng)
	_forest(arena, half, rng, wild)
	_drifts(arena, half, rng)
	_snowfall(arena)
	var life := Node3D.new()
	life.name = "WinterLife"
	arena.add_child(life)
	for i in 2:
		var owl := _owl()
		owl.name = "Owl%d" % i
		ThemeKit.orbit(life, owl, Vector3(rng.randf_range(-8, 8), 0, rng.randf_range(-8, 8)),
			rng.randf_range(24, 32), rng.randf_range(12, 16), 18.0 * (1.0 if i == 0 else -1.0), rng.randf() * TAU, 0.8)
	var fox := _fox()
	fox.name = "ArcticFox"
	ThemeKit.orbit(life, fox, Vector3.ZERO, half * sqrt(2.0) + 3.0, 0.0, -45.0, 1.0)  # clears the corners
	for leg in ["LegFL", "LegRR", "LegFR", "LegRL"]:
		ThemeKit.flap(fox.get_node(leg), "x", 30.0 if leg in ["LegFL", "LegRR"] else -30.0, 0.5)
	for i in 2:
		var deer := _reindeer()
		deer.name = "Reindeer%d" % i
		life.add_child(deer)
		var spots: Array = [Vector3(-half - 9.0, 0, half * 0.4), Vector3(half + 10.0, 0, -half * 0.3)]
		deer.position = spots[i]
		deer.rotation_degrees.y = [70.0, 250.0][i]
		ThemeKit.flap(deer.get_node("Head"), "x", 18.0, 3.2 + i)  # grazing: head down, head up
	# Blizzard: the shared weather emitter turns into dense, sideways-driven snow.
	ThemeKit.weather(arena, Vector2(0.14, 0.14), Color(1, 1, 1, 0.85), 16.0, 20.0, BaseMaterial3D.BILLBOARD_ENABLED)
	arena._rain.direction = Vector3(0.9, -0.45, 0.2)
	Audio.play_ambience(SfxSynth.wind_ambience("winter", 0.9, 520.0))
	out["life"] = life
	return out

static func _ice_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.82, 0.95, 0.82)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	m.roughness = 0.08
	m.metallic_specular = 0.9
	m.rim_enabled = true
	m.rim = 0.5
	m.emission_enabled = true
	m.emission = Color(0.2, 0.45, 0.6)
	m.emission_energy_multiplier = 0.25
	m.resource_name = "Ice"
	return m

## Cover box → stacked, slightly offset ice blocks with a snow cap.
static func _ice_block(body: StaticBody3D, ice: Material, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var cap := ThemeKit.flat(Color(0.96, 0.97, 1.0), 0.9)
	var parts: Array = []
	var cols := 3
	for r in 2:
		var h := size.y * 0.5
		for c in cols:
			var w := size.x / cols
			parts.append([ThemeKit.box(Vector3(w - 0.05, h - 0.04, size.z - 0.05)),
				ThemeKit.xf(Vector3(-size.x * 0.5 + w * (c + 0.5), -size.y * 0.5 + h * (r + 0.5), rng.randf_range(-0.06, 0.06))), ice])
	parts.append([ThemeKit.box(Vector3(size.x + 0.1, 0.18, size.z + 0.1)), ThemeKit.xf(Vector3(0, size.y * 0.5 + 0.06, 0)), cap])
	var mi := MeshInstance3D.new()
	mi.name = "IceBlock"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)

## Corner pillar → a tall snow-loaded spruce.
static func _snow_pine(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var mi := MeshInstance3D.new()
	mi.name = "SnowPine"
	mi.mesh = _pine_mesh(size.y + 6.0, 1.0 + rng.randf() * 0.2, true)
	mi.position.y = -size.y * 0.5
	body.add_child(mi)

## A spruce: trunk + tiers of needles, each tier dusted with snow on top. Origin at the base.
static func _pine_mesh(height: float, girth: float, snowy: bool) -> ArrayMesh:
	var bark := ThemeKit.flat(Color(0.28, 0.2, 0.15), 0.95)
	var needles := ThemeKit.flat(Color(0.1, 0.24, 0.16), 0.9)
	var snow := ThemeKit.flat(Color(0.95, 0.97, 1.0), 0.85)
	var parts: Array = [[ThemeKit.cone(0.35 * girth, 0.2 * girth, height * 0.4, 7), ThemeKit.xf(Vector3(0, height * 0.2, 0)), bark]]
	var tiers := 5
	for t in tiers:
		var f := float(t) / tiers
		var r := (2.4 - 1.9 * f) * girth
		var y := height * (0.22 + 0.15 * t)
		parts.append([ThemeKit.cone(r, 0.05, height * 0.26, 9), ThemeKit.xf(Vector3(0, y, 0)), needles])
		if snowy:
			parts.append([ThemeKit.cone(r * 0.78, 0.04, height * 0.17, 9), ThemeKit.xf(Vector3(0, y + height * 0.06, 0)), snow])
	return ThemeKit.compose(parts)

## Sheets of clear blue ice set into the snow (looks only; the whole lake grips like ice).
static func _ice_sheets(arena: GreyboxArena, half: float, rng: RandomNumberGenerator) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.75, 0.9, 0.7)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.03
	m.metallic_specular = 1.0
	m.resource_name = "LakeIce"
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.radial_segments = 14
	disc.material = m
	var xs: Array = []
	for i in ICE_PATCHES:
		var p := Vector3(rng.randf_range(-half + 6, half - 6), 0.015, rng.randf_range(-half + 6, half - 6))
		if arena.keeps_clear(p, ICE_MAX_RADIUS):
			continue  # race road
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 180.0, 0), Vector3(rng.randf_range(3.0, 6.0), 1.0, rng.randf_range(2.0, 4.0))))
	ThemeKit.scatter(arena, "IcePatches", disc, xs)

## Spruce forest outside the walls: needles and their snow load as two MultiMeshes.
static func _forest(_arena: GreyboxArena, half: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var a: Array = []
	var b: Array = []
	for p in ThemeKit.ring(TREE_COUNT * 2, half + 3.5, half + 15.0, rng):
		if wild.gap(p, 8.0) < 2.4:
			continue
		var xf := ThemeKit.xf(p, Vector3(0, rng.randf() * 360.0, 0), Vector3.ONE * rng.randf_range(0.6, 1.2))
		(a if rng.randf() < 0.55 else b).append(xf)
	wild.cards("Pines", "fir_a", wild.settle(a), Color(0.8, 0.94, 0.92))
	(wild.cards("PineSnow", "fir_b", wild.settle(b), Color(0.85, 0.97, 0.95)).multimesh.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("snow", 1.0)

static func _snow_tiers(height: float) -> Array:
	var snow := ThemeKit.flat(Color(0.95, 0.97, 1.0), 0.85)
	var parts: Array = []
	for t in 5:
		var r := 2.4 - 1.9 * float(t) / 5.0
		parts.append([ThemeKit.cone(r * 0.78, 0.04, height * 0.17, 9), ThemeKit.xf(Vector3(0, height * (0.22 + 0.15 * t) + height * 0.06, 0)), snow])
	return parts

## Wind-blown drifts banked against the inside of the walls and outside them.
static func _drifts(arena: GreyboxArena, half: float, rng: RandomNumberGenerator) -> void:
	var mound := ThemeKit.sphere(1.0, 1.0, 10)
	mound.material = ThemeKit.flat(Color(0.95, 0.97, 1.0), 0.8)
	var xs: Array = []
	for i in DRIFT_COUNT:
		var side := i % 4
		var t := rng.randf_range(-half + 2.0, half - 2.0)
		var d := half - 0.4 if i < DRIFT_COUNT / 2 else half + rng.randf_range(1.5, 3.5)
		var p: Vector3 = [Vector3(t, 0, -d), Vector3(d, 0, t), Vector3(t, 0, d), Vector3(-d, 0, t)][side]
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 360.0, 0), Vector3(rng.randf_range(1.5, 3.0), rng.randf_range(0.35, 0.8), rng.randf_range(0.8, 1.4))))
	ThemeKit.scatter(arena, "SnowDrifts", mound, xs)

## Gentle snowfall all match long (the blizzard shift adds the dense driven snow on top).
static func _snowfall(arena: GreyboxArena) -> void:
	var p := CPUParticles3D.new()
	p.name = "Snowfall"
	p.amount = ThemeKit.particles(SNOWFALL)
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(40, 1, 40)
	p.direction = Vector3(0.15, -1, 0)
	p.spread = 12.0
	p.initial_velocity_min = 2.2
	p.initial_velocity_max = 3.4
	p.gravity = Vector3.ZERO
	p.position.y = 16.0
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = HarborLife._puff_texture()
	m.albedo_color = Color(1, 1, 1, 0.9)
	q.material = m
	p.mesh = q
	p.emitting = true
	arena.add_child(p)

# ---------------------------------------------------------------- animals (low-poly, animated in code)

static func _owl() -> Node3D:
	var root := Node3D.new()
	var white := ThemeKit.flat(Color(0.95, 0.95, 0.93))
	var fleck := ThemeKit.flat(Color(0.25, 0.24, 0.22))
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.26, 0.6, 8), ThemeKit.xf(Vector3.ZERO, Vector3(80, 0, 0)), white],
		[ThemeKit.sphere(0.2), ThemeKit.xf(Vector3(0, 0.12, -0.28)), white],
		[ThemeKit.sphere(0.05), ThemeKit.xf(Vector3(-0.08, 0.16, -0.45)), ThemeKit.flat(Color(1.0, 0.8, 0.1), 0.4, 0.0, 0.6)],
		[ThemeKit.sphere(0.05), ThemeKit.xf(Vector3(0.08, 0.16, -0.45)), ThemeKit.flat(Color(1.0, 0.8, 0.1), 0.4, 0.0, 0.6)],
		[ThemeKit.sphere(0.04), ThemeKit.xf(Vector3(0.05, 0.1, 0.1)), fleck], [ThemeKit.sphere(0.04), ThemeKit.xf(Vector3(-0.06, 0.08, 0.2)), fleck]])
	root.add_child(body)
	for s in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "Wing%s" % ("L" if s < 0 else "R")
		root.add_child(pivot)
		var wing := MeshInstance3D.new()
		wing.mesh = ThemeKit.box(Vector3(0.9, 0.03, 0.38))
		wing.material_override = white
		wing.position = Vector3(s * 0.48, 0, 0)
		pivot.add_child(wing)
		ThemeKit.flap(pivot, "z", 22.0 * s, 1.1)  # slow, silent wingbeats
	return root

static func _fox() -> Node3D:
	var root := Node3D.new()
	var fur := ThemeKit.flat(Color(0.97, 0.97, 0.98), 0.95)
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.18, 0.75, 8), ThemeKit.xf(Vector3(0, 0.42, 0), Vector3(90, 0, 0)), fur],
		[ThemeKit.sphere(0.14), ThemeKit.xf(Vector3(0, 0.55, -0.42)), fur],
		[ThemeKit.cone(0.06, 0.0, 0.16, 5), ThemeKit.xf(Vector3(0, 0.53, -0.6), Vector3(-90, 0, 0)), fur],
		[ThemeKit.cone(0.05, 0.0, 0.12, 4), ThemeKit.xf(Vector3(-0.07, 0.7, -0.42)), fur],
		[ThemeKit.cone(0.05, 0.0, 0.12, 4), ThemeKit.xf(Vector3(0.07, 0.7, -0.42)), fur],
		[ThemeKit.sphere(0.03), ThemeKit.xf(Vector3(0, 0.53, -0.68)), ThemeKit.flat(Color(0.05, 0.05, 0.05))],
		[ThemeKit.sphere(0.11, 0.55, 8), ThemeKit.xf(Vector3(0, 0.45, 0.55), Vector3(70, 0, 0)), fur]])
	root.add_child(body)
	for spec in [["LegFL", -0.08, -0.25], ["LegFR", 0.08, -0.25], ["LegRL", -0.08, 0.25], ["LegRR", 0.08, 0.25]]:
		var pivot := Node3D.new()
		pivot.name = spec[0]
		pivot.position = Vector3(spec[1], 0.36, spec[2])
		root.add_child(pivot)
		var leg := MeshInstance3D.new()
		leg.mesh = ThemeKit.cone(0.035, 0.03, 0.36, 5)
		leg.material_override = fur
		leg.position.y = -0.18
		pivot.add_child(leg)
	return root

static func _reindeer() -> Node3D:
	var root := Node3D.new()
	var coat := ThemeKit.flat(Color(0.42, 0.32, 0.24), 0.95)
	var pale := ThemeKit.flat(Color(0.85, 0.82, 0.76), 0.95)
	var antler := ThemeKit.flat(Color(0.75, 0.68, 0.55), 0.8)
	var parts: Array = [[ThemeKit.sphere(0.38, 1.4, 10), ThemeKit.xf(Vector3(0, 1.15, 0), Vector3(90, 0, 0)), coat],
		[ThemeKit.sphere(0.3, 0.5, 8), ThemeKit.xf(Vector3(0, 1.25, -0.55)), pale]]
	for spec in [[-0.18, -0.5], [0.18, -0.5], [-0.18, 0.5], [0.18, 0.5]]:
		parts.append([ThemeKit.cone(0.07, 0.05, 0.95, 6), ThemeKit.xf(Vector3(spec[0], 0.48, spec[1])), coat])
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose(parts)
	root.add_child(body)
	var head := Node3D.new()  # pivots at the neck so grazing dips the muzzle to the snow
	head.name = "Head"
	head.position = Vector3(0, 1.35, -0.7)
	root.add_child(head)
	var hp: Array = [[ThemeKit.cone(0.12, 0.1, 0.55, 6), ThemeKit.xf(Vector3(0, 0.15, -0.12), Vector3(-30, 0, 0)), coat],
		[ThemeKit.sphere(0.16, 0.42, 8), ThemeKit.xf(Vector3(0, 0.38, -0.32), Vector3(70, 0, 0)), coat]]
	for s in [-1.0, 1.0]:
		hp.append([ThemeKit.cone(0.025, 0.015, 0.7, 4), ThemeKit.xf(Vector3(s * 0.12, 0.75, -0.2), Vector3(-15, 0, s * 25.0)), antler])
		hp.append([ThemeKit.cone(0.02, 0.01, 0.35, 4), ThemeKit.xf(Vector3(s * 0.22, 0.9, -0.35), Vector3(-55, 0, s * 40.0)), antler])
	var hm := MeshInstance3D.new()
	hm.mesh = ThemeKit.compose(hp)
	head.add_child(hm)
	return root
