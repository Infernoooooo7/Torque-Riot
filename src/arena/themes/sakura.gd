extends RefCounted
## Sakura Temple: a temple courtyard in blossom season. Raked gravel floor, stone walls capped with red
## lacquered beams and tiled roofs, shrine pavilions for cover, pagodas on the corners. Around it:
## cherry trees in full bloom, bamboo, torii gates, stone lanterns, a koi pond with koi gliding in it,
## white cranes circling. Petals always drift down. Weather shift = SPRING SHOWER.

const SEED := 113
const TREES := 34
const GROVE := 110  ## blossom on the hills
const BAMBOO := 60
const TORII := 4
const LANTERNS := 12
const PETALS := 180
const KOI := 4
const LACQUER := Color(0.75, 0.1, 0.06)
const ROOF := Color(0.16, 0.17, 0.2)
const BLOSSOM := Color(1.0, 0.56, 0.72)  ## dyes the pictured crowns
## The country round it, built with REDLINE's tools (2.1; see WildYard).
const WILD := {"floor": "bicolour_gravel", "floor_set": {"uv_scale": 0.3, "bump": 0.7},
	"land": "aerial_grass_rock", "rock": "dark_rock_02", "land_set": {"ground_a": Color(0.72, 0.9, 0.42), "ground_b": Color(0.5, 0.72, 0.32), "ground_gain": 1.45, "rock_gain": 1.6, "bands": 0.3},
	"clear": 14.0, "rise": 0.17, "lumps": 38.0, "lump_every": 150.0, "trees_set": {"gain": 1.4, "glow_through": 0.5},
	"woods": [["olive", 90, 20.0, 170.0, 1.6, 2.6, Color(0.75, 1.0, 0.5)], ["pine", 130, 16.0, 220.0, 0.7, 1.2, Color(0.8, 1.05, 0.7)], ["fir_a", 240, 40.0, 260.0, 0.7, 1.3, Color(0.8, 1.0, 0.75)]],
	"ranges": [[430.0, 950.0, -20.0, 300.0, 9], [1000.0, 2300.0, -60.0, 900.0, 21]], "range_set": {"ground_gain": 0.75, "snow_line": 330.0, "snow_soft": 90.0}}

static func dress(arena: GreyboxArena, theme: MapTheme) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var half := arena.tiles * arena.tile_size * 0.5
	ThemeKit.reskin(arena, "Wall", ThemeKit.pbr("castle_wall_slates", 0.4, Color(0.9, 0.88, 0.85), 0.9))
	ThemeKit.reskin(arena, "Ramp", ThemeKit.pbr("castle_wall_slates", 0.5, Color(0.8, 0.78, 0.75), 0.9))
	_wall_caps(arena)
	for b in ThemeKit.bodies(arena, "Container"):
		_shrine(b)
	for b in ThemeKit.bodies(arena, "FloodPole"):
		_pagoda(b)
	var wild := WildYard.new()
	var out := wild.raise(YardFrame.new(arena, theme as RedlineWorldLook, wild), WILD)
	_trees(arena, half, rng, wild)
	_bamboo(half, rng, wild)
	_torii(arena, half)
	_lanterns(arena, half, rng)
	var life := Node3D.new()
	life.name = "TempleLife"
	arena.add_child(life)
	_koi_pond(arena, life, half, rng)
	for i in 2:
		var crane := _crane()
		crane.name = "Crane%d" % i
		ThemeKit.orbit(life, crane, Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-12, 12)), rng.randf_range(26, 34),
			rng.randf_range(16, 22), 30.0 * (1.0 if i == 0 else -1.0), rng.randf() * TAU, 1.2)
		for s in ["WingL", "WingR"]:
			ThemeKit.flap(crane.get_node(s), "z", 28.0 if s == "WingL" else -28.0, 1.6)
	_petals(arena)
	ThemeKit.weather(arena, Vector2(0.02, 0.6), Color(0.8, 0.85, 0.95, 0.3), 20.0, 3.0)  # spring shower
	Audio.play_ambience(SfxSynth.temple_ambience())
	out["life"] = life
	return out

## Red lacquered beam and a little tiled roof along the top of every wall.
static func _wall_caps(arena: GreyboxArena) -> void:
	var beam := ThemeKit.flat(LACQUER, 0.45)
	var tiles := ThemeKit.flat(ROOF, 0.5, 0.3)
	for b in ThemeKit.bodies(arena, "Wall"):
		var parts: Array = []  # one merged mesh per wall body
		for c in b.get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
				var size := ((c as CollisionShape3D).shape as BoxShape3D).size
				var t := (c as CollisionShape3D).transform
				parts.append([ThemeKit.box(Vector3(size.x + 0.04, 0.14, size.z + 0.04)), t * ThemeKit.xf(Vector3(0, size.y * 0.5 - 0.07, 0)), beam])
				parts.append([ThemeKit.box(Vector3(size.x + 0.5, 0.08, size.z + 0.5)), t * ThemeKit.xf(Vector3(0, size.y * 0.5 + 0.05, 0)), tiles])
		if parts.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = "WallCap"
		mi.mesh = ThemeKit.compose(parts)
		b.add_child(mi)

## Cover box → a small shrine pavilion: stone plinth, red posts, a dark flared roof.
static func _shrine(body: StaticBody3D) -> void:
	var size := ThemeKit.hide_box(body)
	var stone := ThemeKit.pbr("castle_wall_slates", 0.9, Color(0.85, 0.83, 0.8), 0.9)
	var post := ThemeKit.flat(LACQUER, 0.45)
	var roof := ThemeKit.flat(ROOF, 0.5, 0.3)
	var parts: Array = [[ThemeKit.box(Vector3(size.x, size.y * 0.35, size.z)), ThemeKit.xf(Vector3(0, -size.y * 0.325, 0)), stone]]
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			parts.append([ThemeKit.cone(0.1, 0.1, size.y * 0.6, 8), ThemeKit.xf(Vector3(sx * (size.x * 0.5 - 0.2), size.y * 0.15, sz * (size.z * 0.5 - 0.2))), post])
	parts.append([ThemeKit.box(Vector3(size.x * 0.92, size.y * 0.55, size.z * 0.7)), ThemeKit.xf(Vector3(0, size.y * 0.12, 0)), ThemeKit.flat(Color(0.35, 0.22, 0.15), 0.8)])
	parts.append([ThemeKit.box(Vector3(size.x + 0.9, 0.12, size.z + 0.9)), ThemeKit.xf(Vector3(0, size.y * 0.5 + 0.02, 0)), roof])
	parts.append([ThemeKit.box(Vector3(size.x * 0.7, 0.2, size.z * 0.55)), ThemeKit.xf(Vector3(0, size.y * 0.5 + 0.18, 0)), roof])
	var mi := MeshInstance3D.new()
	mi.name = "Shrine"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)

## Corner pillar → a five-tier pagoda with flared roofs and a spire.
static func _pagoda(body: StaticBody3D) -> void:
	var size := ThemeKit.hide_box(body)
	var post := ThemeKit.flat(LACQUER, 0.45)
	var roof := ThemeKit.flat(ROOF, 0.5, 0.3)
	var gold := ThemeKit.flat(Color(0.85, 0.65, 0.2), 0.3, 0.8)
	var parts: Array = []
	var tiers := 5
	var h := (size.y + 3.0) / tiers
	for t in tiers:
		var w := 2.6 - t * 0.35
		var y := -size.y * 0.5 + h * t
		parts.append([ThemeKit.box(Vector3(w * 0.6, h * 0.7, w * 0.6)), ThemeKit.xf(Vector3(0, y + h * 0.35, 0)), post])
		parts.append([ThemeKit.cone(w * 0.9, w * 0.45, 0.25, 4), ThemeKit.xf(Vector3(0, y + h * 0.82, 0), Vector3(0, 45, 0)), roof])
	parts.append([ThemeKit.cone(0.08, 0.02, 2.0, 6), ThemeKit.xf(Vector3(0, -size.y * 0.5 + h * tiers + 1.0, 0)), gold])
	var mi := MeshInstance3D.new()
	mi.name = "Pagoda"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)

## Cherry trees in full bloom around the courtyard (trunks + lumpy pink crowns).
static func _trees(arena: GreyboxArena, half: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var bark := ThemeKit.pbr("dark_rock_02", 0.6, Color(0.6, 0.42, 0.36), 0.9)
	var trunk := ThemeKit.compose([[ThemeKit.cone(0.34, 0.18, 3.6, 7), ThemeKit.xf(Vector3(0, 1.7, 0), Vector3(0, 0, 8)), bark],
		[ThemeKit.cone(0.15, 0.07, 2.6, 6), ThemeKit.xf(Vector3(0.8, 3.5, 0), Vector3(0, 0, -42)), bark],
		[ThemeKit.cone(0.13, 0.06, 2.4, 6), ThemeKit.xf(Vector3(-0.7, 3.6, 0.3), Vector3(14, 0, 40)), bark]])
	var xs: Array = []
	var crowns: Array = []
	for p in ThemeKit.ring(TREES, half + 4.0, half + 26.0, rng):
		if wild.gap(p, 8.0) < 2.6:
			continue
		var s := rng.randf_range(0.9, 1.5)
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 360.0, 0), Vector3.ONE * s))
		for k in 3:
			var w := s * rng.randf_range(1.2, 1.6)
			crowns.append(ThemeKit.xf(p + Vector3(rng.randf_range(-1, 1), 2.3 + k * 0.8, rng.randf_range(-1, 1)) * s, Vector3(0, rng.randf() * 360.0, 0), Vector3(w, w * 0.7, w)))
	ThemeKit.scatter(arena, "SakuraTrees", trunk, wild.settle(xs, 0.1))
	for p in ThemeKit.ring(GROVE, half + 26.0, half + 150.0, rng):
		var w := rng.randf_range(1.7, 2.8)
		crowns.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 360.0, 0), Vector3(w, w * 0.85, w)))
	wild.cards("Blossoms", "olive", wild.settle(crowns, 0.0), BLOSSOM, 3, {"dye": 1.0, "gain": 1.0})

static func _bamboo(half: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var xs: Array = []
	for p in ThemeKit.ring(BAMBOO, half + 2.0, half + 10.0, rng):
		xs.append(ThemeKit.xf(p, Vector3(rng.randf_range(-4, 4), rng.randf() * 360.0, rng.randf_range(-4, 4)), Vector3(1.0, 0.7, 1.0) * rng.randf_range(0.6, 1.0)))
	wild.cards("Bamboo", "cypress_a", xs, Color(1.5, 1.9, 0.8), 2)

## Red torii gates standing outside each side of the courtyard.
static func _torii(arena: GreyboxArena, half: float) -> void:
	var red := ThemeKit.flat(LACQUER, 0.45)
	var black := ThemeKit.flat(Color(0.08, 0.08, 0.09), 0.5)
	var gate := ThemeKit.compose([[ThemeKit.cone(0.25, 0.25, 6.0, 10), ThemeKit.xf(Vector3(-2.2, 3.0, 0)), red],
		[ThemeKit.cone(0.25, 0.25, 6.0, 10), ThemeKit.xf(Vector3(2.2, 3.0, 0)), red],
		[ThemeKit.box(Vector3(6.6, 0.35, 0.5)), ThemeKit.xf(Vector3(0, 6.1, 0)), black],
		[ThemeKit.box(Vector3(5.6, 0.25, 0.35)), ThemeKit.xf(Vector3(0, 5.2, 0)), red]])
	var xs: Array = []
	for k in TORII:
		var a := TAU * k / TORII
		xs.append(ThemeKit.xf(Vector3(cos(a), 0, sin(a)) * (half + 8.0), Vector3(0, -rad_to_deg(a) + 90.0, 0)))
	ThemeKit.scatter(arena, "Torii", gate, xs)

## Stone lanterns (toro) with a warm glow.
static func _lanterns(arena: GreyboxArena, half: float, rng: RandomNumberGenerator) -> void:
	var stone := ThemeKit.flat(Color(0.6, 0.58, 0.55), 0.9)
	var lamp := ThemeKit.compose([[ThemeKit.cone(0.35, 0.45, 0.3, 6), ThemeKit.xf(Vector3(0, 0.15, 0)), stone],
		[ThemeKit.cone(0.12, 0.12, 0.9, 6), ThemeKit.xf(Vector3(0, 0.75, 0)), stone],
		[ThemeKit.box(Vector3(0.5, 0.4, 0.5)), ThemeKit.xf(Vector3(0, 1.4, 0)), ThemeKit.flat(Color(1.0, 0.75, 0.4), 0.5, 0.0, 2.5)],
		[ThemeKit.cone(0.6, 0.1, 0.35, 4), ThemeKit.xf(Vector3(0, 1.78, 0), Vector3(0, 45, 0)), stone]])
	var xs: Array = []
	for p in ThemeKit.ring(LANTERNS, half + 1.5, half + 3.0, rng):
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 90.0, 0)))
	ThemeKit.scatter(arena, "Lanterns", lamp, xs)

## A koi pond beyond the north wall with koi gliding in circles.
static func _koi_pond(arena: GreyboxArena, life: Node3D, half: float, rng: RandomNumberGenerator) -> void:
	var centre := Vector3(0, 0.02, -(half + 16.0))
	var water := MeshInstance3D.new()
	water.name = "KoiPond"
	var disc := CylinderMesh.new()
	disc.top_radius = 9.0
	disc.bottom_radius = 9.0
	disc.height = 0.04
	disc.radial_segments = 32
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.08, 0.2, 0.22)
	wm.metallic = 0.3
	wm.roughness = 0.05
	disc.material = wm
	water.mesh = disc
	water.position = centre
	arena.add_child(water)
	var colors: Array = [[Color(1.0, 0.45, 0.1), Color(1, 1, 1)], [Color(1, 1, 1), Color(0.9, 0.1, 0.05)], [Color(1.0, 0.7, 0.1), Color(1.0, 0.7, 0.1)], [Color(0.1, 0.1, 0.1), Color(1.0, 0.5, 0.1)]]
	for i in KOI:
		var fish := Node3D.new()
		fish.name = "Koi%d" % i
		var body := MeshInstance3D.new()
		body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.16, 0.7, 8), ThemeKit.xf(Vector3.ZERO, Vector3(90, 0, 0)), ThemeKit.flat(colors[i][0], 0.4)],
			[ThemeKit.sphere(0.09), ThemeKit.xf(Vector3(0, 0.05, -0.05)), ThemeKit.flat(colors[i][1], 0.4)],
			[ThemeKit.box(Vector3(0.02, 0.16, 0.2)), ThemeKit.xf(Vector3(0, 0, 0.42)), ThemeKit.flat(colors[i][0], 0.4)]])
		fish.add_child(body)
		ThemeKit.orbit(life, fish, centre, rng.randf_range(2.0, 6.5), -0.05, rng.randf_range(10.0, 16.0) * (1.0 if i % 2 == 0 else -1.0), rng.randf() * TAU)

## Cherry petals drifting down all match.
static func _petals(arena: GreyboxArena) -> void:
	var p := CPUParticles3D.new()
	p.name = "Petals"
	p.amount = ThemeKit.particles(PETALS)
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(40, 1, 40)
	p.direction = Vector3(0.4, -1, 0.15)
	p.spread = 25.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.2
	p.gravity = Vector3.ZERO
	p.angular_velocity_min = -180.0
	p.angular_velocity_max = 180.0
	p.position.y = 14.0
	var q := QuadMesh.new()
	q.size = Vector2(0.12, 0.08)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = HarborLife._puff_texture()
	m.albedo_color = Color(1.0, 0.75, 0.85, 0.95)
	q.material = m
	p.mesh = q
	p.emitting = true
	arena.add_child(p)

static func _crane() -> Node3D:
	var root := Node3D.new()
	var white := ThemeKit.flat(Color(0.97, 0.97, 0.95), 0.8)
	var black := ThemeKit.flat(Color(0.05, 0.05, 0.05), 0.8)
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.2, 0.7, 8), ThemeKit.xf(Vector3.ZERO, Vector3(90, 0, 0)), white],
		[ThemeKit.cone(0.04, 0.03, 0.6, 5), ThemeKit.xf(Vector3(0, 0.05, -0.55), Vector3(-80, 0, 0)), white],
		[ThemeKit.sphere(0.07), ThemeKit.xf(Vector3(0, 0.08, -0.85)), ThemeKit.flat(Color(0.85, 0.1, 0.1), 0.6)],
		[ThemeKit.cone(0.02, 0.0, 0.18, 4), ThemeKit.xf(Vector3(0, 0.06, -0.98), Vector3(-90, 0, 0)), black],
		[ThemeKit.cone(0.015, 0.015, 0.7, 4), ThemeKit.xf(Vector3(0, -0.05, 0.6), Vector3(80, 0, 0)), black]])
	root.add_child(body)
	for s in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "Wing%s" % ("L" if s < 0 else "R")
		root.add_child(pivot)
		var wing := MeshInstance3D.new()
		wing.mesh = ThemeKit.compose([[ThemeKit.box(Vector3(1.1, 0.03, 0.38)), ThemeKit.xf(Vector3(s * 0.55, 0, 0)), white],
			[ThemeKit.box(Vector3(0.3, 0.035, 0.38)), ThemeKit.xf(Vector3(s * 1.0, 0, 0.02)), black]])
		pivot.add_child(wing)
	return root
