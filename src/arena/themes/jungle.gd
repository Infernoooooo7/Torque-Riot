extends RefCounted
## The Jungle: overgrown temple ruins in an Amazon clearing. Mossy stone blocks for cover, ruined
## walls, giant kapok trees on the corners, a wall of rainforest all round, light shafts through the
## canopy, and wildlife: scarlet macaws and blue-and-yellow macaws circling, toucans on the trees,
## a spider monkey swinging, a jaguar prowling the treeline. Tropical downpour on the rain shift.

const SEED := 41
const TREE_COUNT := 46
const FERN_COUNT := 60
const TRUNK := 15.0  ## m
## The country round it, built with REDLINE's tools (2.1; see WildYard).
const WILD := {"floor": "forest_leaves_02", "floor_set": {"uv_scale": 0.24, "bump": 0.8},
	"land": "aerial_grass_rock", "rock": "mossy_rock", "land_set": {"ground_a": Color(0.42, 0.62, 0.24), "ground_b": Color(0.28, 0.45, 0.16), "ground_gain": 1.3, "rock_gain": 1.3, "rock_tint": Color(0.75, 0.9, 0.65), "bands": 0.3},
	"clear": 27.0, "rise": 0.3, "lumps": 46.0, "lump_every": 140.0, "trees_set": {"gain": 1.25, "glow_through": 0.55},
	"woods": [["olive", 190, 2.5, 30.0, 1.2, 2.4, Color(0.5, 0.95, 0.36)], ["olive", 420, 14.0, 190.0, 2.8, 4.8, Color(0.42, 0.82, 0.32)], ["pine", 130, 8.0, 200.0, 1.1, 1.9, Color(0.6, 1.0, 0.45)]],
	"ranges": [[420.0, 900.0, -20.0, 330.0, 5]], "range_set": {"ground_gain": 0.8}}

static func dress(arena: GreyboxArena, theme: MapTheme) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var stone := ThemeKit.pbr("mossy_rock", 0.35, Color(0.85, 0.9, 0.8))
	ThemeKit.reskin(arena, "Wall", stone)
	ThemeKit.reskin(arena, "Ramp", ThemeKit.pbr("mossy_rock", 0.5, Color(0.7, 0.65, 0.55)))
	for b in ThemeKit.bodies(arena, "Container"):
		_ruin_block(b, stone, rng)
	for b in ThemeKit.bodies(arena, "FloodPole"):
		_kapok(b, rng)
	var half := arena.tiles * arena.tile_size * 0.5
	var wild := WildYard.new()
	var out := wild.raise(YardFrame.new(arena, theme as RedlineWorldLook, wild), WILD)
	_forest(arena, half, rng, wild)
	_ferns(arena, half, rng)
	_shafts(arena, rng)
	var life := Node3D.new()
	life.name = "JungleLife"
	arena.add_child(life)
	for i in 3:
		var colors: Array = [[Color(0.85, 0.08, 0.05), Color(0.1, 0.35, 0.85)], [Color(0.1, 0.4, 0.9), Color(0.98, 0.8, 0.1)],
			[Color(0.85, 0.08, 0.05), Color(0.98, 0.8, 0.1)]][i]
		var bird := _macaw(colors[0], colors[1])
		bird.name = "Macaw%d" % i
		ThemeKit.orbit(life, bird, Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-10, 10)),
			rng.randf_range(22, 34), rng.randf_range(11, 16), rng.randf_range(14, 20) * (1.0 if i % 2 == 0 else -1.0),
			rng.randf() * TAU, 1.2)
	for i in 2:
		var t := _toucan()
		t.name = "Toucan%d" % i
		life.add_child(t)
		var perch: Array = [Vector3(-half + 0.2, 6.2, -half + 1.6), Vector3(half - 1.6, 6.6, half - 0.2)]
		var face: Array = [45.0, 225.0]
		t.position = perch[i]
		t.rotation_degrees.y = face[i]
		ThemeKit.flap(t.get_node("Head"), "x", 12.0, 1.3)
	var monkey := _monkey()
	monkey.name = "Monkey"
	life.add_child(monkey)
	monkey.position = Vector3(half - 0.2, 7.0, -half + 0.2)
	ThemeKit.flap(monkey, "z", 28.0, 2.4)  # swinging from the branch
	var jaguar := _jaguar()
	jaguar.name = "Jaguar"
	ThemeKit.orbit(life, jaguar, Vector3.ZERO, half * sqrt(2.0) + 4.0, 0.0, 60.0, 0.0)  # clears the corners
	for leg in ["LegFL", "LegRR", "LegFR", "LegRL"]:
		ThemeKit.flap(jaguar.get_node(leg), "x", 25.0 if leg in ["LegFL", "LegRR"] else -25.0, 0.9)
	ThemeKit.weather(arena, Vector2(0.025, 0.7), Color(0.75, 0.85, 0.8, 0.35), 26.0, 3.0)
	Audio.play_ambience(SfxSynth.jungle_ambience())
	out["life"] = life
	return out

## Cover box → a stack of mossy temple stones with a vine or two.
static func _ruin_block(body: StaticBody3D, stone: Material, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var parts: Array = []
	var rows := 2
	for r in rows:
		var h := size.y / rows
		var offset := rng.randf_range(-0.15, 0.15)
		parts.append([ThemeKit.box(Vector3(size.x * 0.5 - 0.06, h - 0.05, size.z - 0.05)),
			ThemeKit.xf(Vector3(-size.x * 0.25 + offset, -size.y * 0.5 + h * (r + 0.5), 0)), stone])
		parts.append([ThemeKit.box(Vector3(size.x * 0.5 - 0.06, h - 0.05, size.z - 0.05)),
			ThemeKit.xf(Vector3(size.x * 0.25 + offset, -size.y * 0.5 + h * (r + 0.5), 0)), stone])
	var vine := ThemeKit.flat(Color(0.15, 0.4, 0.12), 0.9)
	for v in 3:
		parts.append([ThemeKit.cone(0.04, 0.04, size.y * rng.randf_range(0.5, 0.9), 5),
			ThemeKit.xf(Vector3(rng.randf_range(-size.x, size.x) * 0.45, size.y * 0.1, size.z * 0.5 + 0.03)), vine])
	var mi := MeshInstance3D.new()
	mi.name = "Ruin"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)

## Corner pillar → giant kapok trunk with buttress roots and a canopy.
static func _kapok(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var bark := ThemeKit.flat(Color(0.32, 0.25, 0.18), 0.95)
	var parts: Array = []
	parts.append([ThemeKit.cone(1.1, 0.6, size.y + 4.0, 10), ThemeKit.xf(Vector3(0, 2.0, 0)), bark])
	for k in 4:
		parts.append([ThemeKit.box(Vector3(0.25, 1.6, 1.8)), ThemeKit.xf(Vector3(0, -size.y * 0.5 + 0.8, 0), Vector3(0, k * 90.0 + 20.0, 0)), bark])
	var mi := MeshInstance3D.new()
	mi.name = "Kapok"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)

## Forest giants round the ruins: buttressed trunks under wide crowns, over the thicket (WILD's woods).
static func _forest(arena: GreyboxArena, half: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var bark := ThemeKit.pbr("mossy_rock", 0.4, Color(0.62, 0.5, 0.36), 0.95)
	var parts: Array = [[ThemeKit.cone(0.62, 0.36, TRUNK, 9), ThemeKit.xf(Vector3(0, TRUNK * 0.5, 0)), bark]]
	for k in 4:
		parts.append([ThemeKit.cone(0.5, 0.05, 3.4, 5), ThemeKit.xf(Vector3(cos(k * PI * 0.5 + 0.4), 1.2, sin(k * PI * 0.5 + 0.4)) * 0.62 + Vector3(0, 0.6, 0)), bark])
	var trunks: Array = []
	var crowns: Array = []
	for p in ThemeKit.ring(TREE_COUNT, half + 4.0, half + 24.0, rng):
		if wild.gap(p, 8.0) < 3.0:
			continue
		var s := rng.randf_range(0.8, 1.35)
		trunks.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 360.0, 0), Vector3.ONE * s))
		for k in 3:  # a crown is three pictures at three heights
			var w := s * rng.randf_range(2.3, 3.2)
			crowns.append(ThemeKit.xf(p + Vector3(rng.randf_range(-2, 2), (TRUNK * 0.62 + k * 1.6) * s, rng.randf_range(-2, 2)), Vector3(0, rng.randf() * 360.0, 0), Vector3(w, w * 0.72, w)))
	var kapoks: Array = []
	for b in ThemeKit.bodies(arena, "FloodPole"):  # the kapoks' own crowns, on the corners
		for k in 3:
			kapoks.append(ThemeKit.xf(b.position + Vector3(rng.randf_range(-1, 1), 3.5 + k * 1.5, rng.randf_range(-1, 1)), Vector3(0, rng.randf() * 360.0, 0), Vector3(2.6, 1.5, 2.6)))
	ThemeKit.scatter(arena, "Trunks", ThemeKit.compose(parts), wild.settle(trunks, 0.1))
	wild.cards("Canopy", "olive", wild.settle(crowns, 0.0), Color(0.46, 0.9, 0.34), 2)
	if not kapoks.is_empty():
		wild.cards("KapokCrowns", "olive", kapoks, Color(0.46, 0.9, 0.34))

static func _ferns(arena: GreyboxArena, half: float, rng: RandomNumberGenerator) -> void:
	var fern := ThemeKit.compose([[ThemeKit.cone(0.0, 0.9, 0.7, 6), ThemeKit.xf(Vector3(0, 0.35, 0)), ThemeKit.flat(Color(0.18, 0.5, 0.14))],
		[ThemeKit.sphere(0.6, 0.5, 6), ThemeKit.xf(Vector3(0.4, 0.3, 0.2)), ThemeKit.flat(Color(0.12, 0.4, 0.1))]])
	var xs: Array = []
	for i in FERN_COUNT:  # along the inside of the walls, out of the driving line
		var side := i % 4
		var t := rng.randf_range(-half + 2.0, half - 2.0)
		var d := half - rng.randf_range(0.6, 1.4)
		var p: Vector3 = [Vector3(t, 0, -d), Vector3(d, 0, t), Vector3(t, 0, d), Vector3(-d, 0, t)][side]
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 360.0, 0), Vector3.ONE * rng.randf_range(0.7, 1.4)))
	ThemeKit.scatter(arena, "Ferns", fern, xs)

## Warm light shafts slanting through the canopy (fake volumetrics, unshaded additive).
static func _shafts(arena: GreyboxArena, rng: RandomNumberGenerator) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(1.0, 0.9, 0.6, 0.05)
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 3.0
	m.distance_fade_max_distance = 12.0
	var shaft := ThemeKit.cone(2.2, 0.6, 24.0, 8)
	shaft.material = m
	var xs: Array = []
	for i in 6:
		xs.append(ThemeKit.xf(Vector3(rng.randf_range(-30, 30), 10.0, rng.randf_range(-30, 30)), Vector3(-25, 30, 0)))
	arena._cones.append(ThemeKit.scatter(arena, "LightShafts", shaft, xs))  # fake volumetrics: preset light_cones

# ---------------------------------------------------------------- animals (low-poly, animated in code)

static func _macaw(body_c: Color, wing_c: Color) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.22, 0.5, 8), ThemeKit.xf(Vector3.ZERO, Vector3(90, 0, 0)), ThemeKit.flat(body_c)],
		[ThemeKit.sphere(0.15), ThemeKit.xf(Vector3(0, 0.08, -0.28)), ThemeKit.flat(body_c)],
		[ThemeKit.cone(0.06, 0.0, 0.12, 5), ThemeKit.xf(Vector3(0, 0.05, -0.43), Vector3(-90, 0, 0)), ThemeKit.flat(Color(0.1, 0.1, 0.1))],
		[ThemeKit.box(Vector3(0.12, 0.02, 0.7)), ThemeKit.xf(Vector3(0, -0.02, 0.5)), ThemeKit.flat(wing_c)]])
	root.add_child(body)
	for s in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "Wing%s" % ("L" if s < 0 else "R")
		root.add_child(pivot)
		var wing := MeshInstance3D.new()
		wing.mesh = ThemeKit.box(Vector3(0.75, 0.03, 0.3))
		wing.material_override = ThemeKit.flat(wing_c)
		wing.position = Vector3(s * 0.4, 0, 0)
		pivot.add_child(wing)
		ThemeKit.flap(pivot, "z", 35.0 * s, 0.55)
	return root

static func _toucan() -> Node3D:
	var root := Node3D.new()
	var black := ThemeKit.flat(Color(0.05, 0.05, 0.06))
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.18, 0.42, 8), ThemeKit.xf(Vector3(0, 0.2, 0)), black],
		[ThemeKit.sphere(0.1), ThemeKit.xf(Vector3(0, 0.3, -0.12)), ThemeKit.flat(Color(0.98, 0.9, 0.5))]])
	root.add_child(body)
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 0.42, -0.05)
	root.add_child(head)
	var hm := MeshInstance3D.new()
	hm.mesh = ThemeKit.compose([[ThemeKit.sphere(0.11), ThemeKit.xf(Vector3.ZERO), black],
		[ThemeKit.cone(0.08, 0.02, 0.36, 6), ThemeKit.xf(Vector3(0, -0.02, -0.25), Vector3(-80, 0, 0)), ThemeKit.flat(Color(1.0, 0.55, 0.05))]])
	head.add_child(hm)
	return root

static func _monkey() -> Node3D:
	var root := Node3D.new()  # pivot at the hand on the branch: the body hangs below and swings
	var fur := ThemeKit.flat(Color(0.32, 0.2, 0.12))
	var mi := MeshInstance3D.new()
	mi.mesh = ThemeKit.compose([[ThemeKit.cone(0.04, 0.04, 0.7, 5), ThemeKit.xf(Vector3(0, -0.35, 0)), fur],
		[ThemeKit.sphere(0.22, 0.5, 8), ThemeKit.xf(Vector3(0, -0.85, 0)), fur],
		[ThemeKit.sphere(0.15), ThemeKit.xf(Vector3(0, -0.5, 0.05)), fur],
		[ThemeKit.sphere(0.09), ThemeKit.xf(Vector3(0, -0.5, -0.09)), ThemeKit.flat(Color(0.75, 0.6, 0.45))],
		[ThemeKit.cone(0.03, 0.02, 0.9, 5), ThemeKit.xf(Vector3(0, -1.3, 0.25), Vector3(35, 0, 0)), fur]])
	root.add_child(mi)
	return root

static func _jaguar() -> Node3D:
	var root := Node3D.new()
	var coat := ThemeKit.flat(Color(0.85, 0.6, 0.22))
	var spot := ThemeKit.flat(Color(0.12, 0.08, 0.05))
	var body := MeshInstance3D.new()
	var parts: Array = [[ThemeKit.sphere(0.35, 1.5, 10), ThemeKit.xf(Vector3(0, 0.75, 0), Vector3(90, 0, 0)), coat],
		[ThemeKit.sphere(0.26), ThemeKit.xf(Vector3(0, 0.95, -0.85)), coat],
		[ThemeKit.cone(0.06, 0.03, 1.0, 5), ThemeKit.xf(Vector3(0, 0.85, 1.1), Vector3(60, 0, 0)), coat]]
	for k in 8:
		parts.append([ThemeKit.sphere(0.07), ThemeKit.xf(Vector3((k % 3 - 1) * 0.22, 0.98 + (k % 2) * 0.05, -0.5 + k * 0.14)), spot])
	body.mesh = ThemeKit.compose(parts)
	root.add_child(body)
	for spec in [["LegFL", -0.2, -0.55], ["LegFR", 0.2, -0.55], ["LegRL", -0.2, 0.55], ["LegRR", 0.2, 0.55]]:
		var pivot := Node3D.new()
		pivot.name = spec[0]
		pivot.position = Vector3(spec[1], 0.65, spec[2])
		root.add_child(pivot)
		var leg := MeshInstance3D.new()
		leg.mesh = ThemeKit.cone(0.08, 0.07, 0.65, 6)
		leg.material_override = coat
		leg.position.y = -0.32
		pivot.add_child(leg)
	return root
