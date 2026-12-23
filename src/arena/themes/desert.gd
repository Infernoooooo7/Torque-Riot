extends RefCounted
## Desert Arena: a sun-baked canyon floor. Sand floor, cracked sandstone walls, sandstone hoodoos
## (wind-carved rock towers) for cover, giant saguaros on the corners, dunes, cacti and flat-topped
## mesas all round, sand always drifting low over the ground; tumbleweeds rolling past, vultures
## circling, a camel caravan plodding along the dunes, a lizard doing push-ups on a rock.
## Weather shift = SANDSTORM (dense blown sand + thick haze).

const SEED := 89
const DUNES := 30
const CACTI := 40
const MESAS := 8
const MESA_SINK := 17.0  ## m into the slope they stand on
const BLOWING_SAND := 140
## The country round it, built with REDLINE's tools (2.1; see WildYard).
const WILD := {"floor": "aerial_sand", "floor_set": {"uv_scale": 0.22, "bump": 0.9},
	"land": "aerial_sand", "rock": "sandstone_cracks", "land_set": {"ground_a": Color(1.0, 0.86, 0.66), "ground_b": Color(0.95, 0.72, 0.5), "ground_gain": 1.3, "rock_tint": Color(1.0, 0.68, 0.46), "rock_gain": 1.35},
	"clear": 38.0, "rise": 0.05, "lumps": 34.0, "lump_every": 120.0, "trees_set": {"gain": 1.5},
	"woods": [["olive", 90, 4.0, 150.0, 0.25, 0.6, Color(1.5, 1.25, 0.8)], ["olive", 24, 20.0, 150.0, 0.9, 1.4, Color(1.1, 1.05, 0.6)]],
	"ranges": [[420.0, 980.0, -30.0, 330.0, 8], [1000.0, 2200.0, -60.0, 620.0, 17]], "range_set": {"ground_a": Color(1.0, 0.7, 0.48), "ground_b": Color(0.9, 0.58, 0.4)}}

static func dress(arena: GreyboxArena, theme: MapTheme) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var half := arena.tiles * arena.tile_size * 0.5
	var sandstone := ThemeKit.pbr("sandstone_cracks", 0.35, Color(1.0, 0.88, 0.75), 0.95)
	ThemeKit.reskin(arena, "Wall", sandstone)
	ThemeKit.reskin(arena, "Ramp", ThemeKit.pbr("sandstone_cracks", 0.5, Color(0.95, 0.8, 0.65), 0.95))
	var hoodoos := ThemeKit.bodies(arena, "Container")
	for b in hoodoos:
		_hoodoo(b, rng)
	for b in ThemeKit.bodies(arena, "FloodPole"):
		_saguaro_on(b, rng)
	var wild := WildYard.new()
	var out := wild.raise(YardFrame.new(arena, theme as RedlineWorldLook, wild), WILD)
	_dunes(arena, half, rng, wild)
	_cacti(arena, half, rng, wild)
	_mesas(arena, half, rng, wild)
	_blowing_sand(arena)
	var life := Node3D.new()
	life.name = "DesertLife"
	arena.add_child(life)
	for i in 2:
		var weed := _tumbleweed()
		weed.name = "Tumbleweed%d" % i
		ThemeKit.orbit(life, weed, Vector3.ZERO, half * sqrt(2.0) + 3.0 + i * 5.0, 0.6, 34.0 + i * 12.0, i * 2.5, 0.4)
		var spin := weed.create_tween().set_loops()
		spin.tween_property(weed, "rotation:x", -TAU, 1.4).as_relative()
	for i in 2:
		var v := _vulture()
		v.name = "Vulture%d" % i
		ThemeKit.orbit(life, v, Vector3(rng.randf_range(-15, 15), 0, rng.randf_range(-15, 15)), rng.randf_range(20, 30),
			rng.randf_range(22, 30), 26.0 * (1.0 if i == 0 else -1.0), rng.randf() * TAU, 1.5)
		for s in ["WingL", "WingR"]:
			ThemeKit.flap(v.get_node(s), "z", 10.0 if s == "WingL" else -10.0, 2.8)  # soaring, barely flapping
	for i in 2:
		var camel := _camel()
		camel.name = "Camel%d" % i
		ThemeKit.orbit(life, camel, Vector3.ZERO, half + 34.0, 0.0, 180.0, -0.08 * i, 0.0)
		for leg in ["LegFL", "LegRR", "LegFR", "LegRL"]:
			ThemeKit.flap(camel.get_node(leg), "x", 18.0 if leg in ["LegFL", "LegRR"] else -18.0, 1.6)
	var lizard := _lizard()
	lizard.name = "Lizard"
	life.add_child(lizard)
	if not hoodoos.is_empty():
		lizard.position = hoodoos[0].global_position + Vector3(0.5, 2.0, 0.3)
	var pushups := lizard.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	pushups.tween_property(lizard, "position:y", 0.06, 0.25).as_relative()
	pushups.tween_property(lizard, "position:y", -0.06, 0.25).as_relative()
	pushups.tween_interval(1.5)
	# Sandstorm: thick, driven sand (the shift also thickens the haze via MapTheme.weather_fog_mult).
	ThemeKit.weather(arena, Vector2(0.9, 0.9), Color(0.85, 0.68, 0.45, 0.5), 18.0, 25.0, BaseMaterial3D.BILLBOARD_ENABLED)
	arena._rain.direction = Vector3(1.0, -0.25, 0.3)
	Audio.play_ambience(SfxSynth.wind_ambience("desert", 0.6, 320.0))
	out["life"] = life
	return out

## Cover box → a sandstone hoodoo: stacked, weathered slabs with a cap rock.
static func _hoodoo(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var cols: Array = [Color(0.85, 0.55, 0.35), Color(0.92, 0.7, 0.5), Color(0.78, 0.48, 0.3)]
	var parts: Array = []
	var layers := 4
	for l in layers:
		var h := size.y / layers
		var shrink := rng.randf_range(0.9, 1.0) - 0.04 * l
		var m := ThemeKit.pbr("sandstone_cracks", 0.8, cols[l % cols.size()], 0.95)
		parts.append([ThemeKit.box(Vector3(size.x * shrink, h - 0.02, size.z * shrink)),
			ThemeKit.xf(Vector3(rng.randf_range(-0.1, 0.1), -size.y * 0.5 + h * (l + 0.5), rng.randf_range(-0.06, 0.06))), m])
	parts.append([ThemeKit.box(Vector3(size.x * 1.04, 0.3, size.z * 1.08)), ThemeKit.xf(Vector3(0, size.y * 0.5 + 0.1, 0), Vector3(0, 0, rng.randf_range(-3, 3))),
		ThemeKit.pbr("sandstone_cracks", 0.8, Color(0.6, 0.4, 0.3), 0.95)])
	var mi := MeshInstance3D.new()
	mi.name = "Hoodoo"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)

## A saguaro: ribbed trunk with arms turning upward. Origin at the base.
static func _saguaro(height: float, arms: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var green := ThemeKit.flat(Color(0.28, 0.45, 0.24), 0.8)
	var r := height * 0.06
	var parts: Array = [[ThemeKit.cone(r, r * 0.9, height, 10), ThemeKit.xf(Vector3(0, height * 0.5, 0)), green],
		[ThemeKit.sphere(r * 0.9), ThemeKit.xf(Vector3(0, height, 0)), green]]
	for k in arms:
		var side := 1.0 if k % 2 == 0 else -1.0
		var yaw := rng.randf_range(0, 360)
		var b := Basis(Vector3.UP, deg_to_rad(yaw))
		var y := height * rng.randf_range(0.35, 0.6)
		var out := height * 0.18
		var up := height * rng.randf_range(0.2, 0.35)
		parts.append([ThemeKit.cone(r * 0.65, r * 0.65, out, 8), Transform3D(b * Basis(Vector3.FORWARD, side * PI * 0.5), b * Vector3(side * out * 0.5, y, 0)), green])
		parts.append([ThemeKit.cone(r * 0.65, r * 0.6, up, 8), Transform3D(b, b * Vector3(side * out, y + up * 0.5, 0)), green])
		parts.append([ThemeKit.sphere(r * 0.6), ThemeKit.xf(b * Vector3(side * out, y + up, 0)), green])
	return ThemeKit.compose(parts)

static func _saguaro_on(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var mi := MeshInstance3D.new()
	mi.name = "Saguaro"
	mi.mesh = _saguaro(size.y + 2.0, 3, rng)
	mi.position.y = -size.y * 0.5
	body.add_child(mi)

static func _dunes(arena: GreyboxArena, half: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var dune := ThemeKit.sphere(1.0, 1.0, 16)
	dune.material = ThemeKit.pbr("aerial_sand", 0.08, Color(1.0, 0.9, 0.72), 0.95)
	var xs: Array = []
	for q in ThemeKit.ring(DUNES, half + 10.0, half + 55.0, rng):
		var w := rng.randf_range(12.0, 26.0)
		var p := ThemeKit.outside(q, half + w + 2.0)  # the whole dune stays outside the walls
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 180.0, 0), Vector3(w, rng.randf_range(2.5, 7.0), w * rng.randf_range(0.35, 0.6))))
	ThemeKit.scatter(arena, "Dunes", dune, wild.settle(xs))

static func _cacti(arena: GreyboxArena, half: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var xs: Array = []
	for p in ThemeKit.ring(CACTI, half + 3.0, half + 30.0, rng):
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 360.0, 0), Vector3.ONE * rng.randf_range(0.5, 1.2)))
	ThemeKit.scatter(arena, "Cacti", _saguaro(6.0, 2, rng), wild.settle(xs))

## Flat-topped mesas on the horizon.
static func _mesas(arena: GreyboxArena, half: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var rock := ThemeKit.pbr("sandstone_cracks", 0.05, Color(0.85, 0.55, 0.38), 0.95)
	var mesa := ThemeKit.compose([[ThemeKit.cone(1.0, 0.85, 1.0, 9), ThemeKit.xf(Vector3(0, 0.5, 0)), rock],
		[ThemeKit.cone(1.3, 1.0, 0.25, 9), ThemeKit.xf(Vector3(0, 0.12, 0)), rock]])
	var xs: Array = []
	for p in ThemeKit.ring(MESAS, half + 90.0, half + 130.0, rng):
		var w := rng.randf_range(18.0, 40.0)
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 360.0, 0), Vector3(w, rng.randf_range(34.0, 52.0), w * rng.randf_range(0.6, 1.0))))
	ThemeKit.scatter(arena, "Mesas", mesa, wild.settle(xs, MESA_SINK))

## Sand always drifting low across the floor.
static func _blowing_sand(arena: GreyboxArena) -> void:
	var p := CPUParticles3D.new()
	p.name = "BlowingSand"
	p.amount = ThemeKit.particles(BLOWING_SAND)
	p.lifetime = 4.0
	p.preprocess = 4.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(40, 0.4, 40)
	p.direction = Vector3(1, 0.05, 0.3)
	p.spread = 10.0
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 9.0
	p.gravity = Vector3.ZERO
	p.position = Vector3(-10, 0.5, 0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 2.2
	var q := QuadMesh.new()
	q.size = Vector2(1.4, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = HarborLife._puff_texture()
	m.albedo_color = Color(0.9, 0.75, 0.55, 0.22)
	q.material = m
	p.mesh = q
	p.emitting = true
	arena.add_child(p)

# ---------------------------------------------------------------- wildlife (low-poly, animated in code)

static func _tumbleweed() -> Node3D:
	var root := Node3D.new()
	var twig := ThemeKit.flat(Color(0.55, 0.42, 0.25), 0.95)
	var parts: Array = []
	for k in 10:
		var a := k * 37.0
		parts.append([ThemeKit.cone(0.03, 0.03, 1.1, 4), ThemeKit.xf(Vector3.ZERO, Vector3(a, a * 1.7, a * 0.6)), twig])
	parts.append([ThemeKit.sphere(0.4), ThemeKit.xf(Vector3.ZERO), ThemeKit.flat(Color(0.6, 0.48, 0.3, 1), 1.0)])
	var mi := MeshInstance3D.new()
	mi.mesh = ThemeKit.compose(parts)
	mi.scale = Vector3.ONE * 0.9
	root.add_child(mi)
	return root

static func _vulture() -> Node3D:
	var root := Node3D.new()
	var dark := ThemeKit.flat(Color(0.12, 0.1, 0.1), 0.9)
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.3, 0.9, 8), ThemeKit.xf(Vector3.ZERO, Vector3(90, 0, 0)), dark],
		[ThemeKit.sphere(0.12), ThemeKit.xf(Vector3(0, 0.1, -0.55)), ThemeKit.flat(Color(0.75, 0.4, 0.35))],
		[ThemeKit.cone(0.05, 0.0, 0.14, 5), ThemeKit.xf(Vector3(0, 0.08, -0.7), Vector3(-90, 0, 0)), ThemeKit.flat(Color(0.85, 0.8, 0.6))],
		[ThemeKit.box(Vector3(0.4, 0.04, 0.45)), ThemeKit.xf(Vector3(0, 0, 0.6)), dark]])
	root.add_child(body)
	for s in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "Wing%s" % ("L" if s < 0 else "R")
		root.add_child(pivot)
		var wing := MeshInstance3D.new()
		wing.mesh = ThemeKit.box(Vector3(1.6, 0.04, 0.55))
		wing.material_override = dark
		wing.position = Vector3(s * 0.85, 0, 0)
		pivot.add_child(wing)
	return root

static func _camel() -> Node3D:
	var root := Node3D.new()
	var coat := ThemeKit.flat(Color(0.78, 0.6, 0.4), 0.95)
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.55, 1.8, 10), ThemeKit.xf(Vector3(0, 1.9, 0), Vector3(90, 0, 0)), coat],
		[ThemeKit.sphere(0.45, 0.8, 8), ThemeKit.xf(Vector3(0, 2.35, 0.1)), coat],
		[ThemeKit.cone(0.16, 0.12, 1.1, 6), ThemeKit.xf(Vector3(0, 2.4, -1.0), Vector3(-35, 0, 0)), coat],
		[ThemeKit.sphere(0.2, 0.5, 8), ThemeKit.xf(Vector3(0, 2.85, -1.35), Vector3(80, 0, 0)), coat]])
	root.add_child(body)
	for spec in [["LegFL", -0.25, -0.6], ["LegFR", 0.25, -0.6], ["LegRL", -0.25, 0.6], ["LegRR", 0.25, 0.6]]:
		var pivot := Node3D.new()
		pivot.name = spec[0]
		pivot.position = Vector3(spec[1], 1.6, spec[2])
		root.add_child(pivot)
		var leg := MeshInstance3D.new()
		leg.mesh = ThemeKit.cone(0.09, 0.07, 1.6, 6)
		leg.material_override = coat
		leg.position.y = -0.8
		pivot.add_child(leg)
	return root

static func _lizard() -> Node3D:
	var root := Node3D.new()
	var skin := ThemeKit.flat(Color(0.55, 0.45, 0.3), 0.8)
	var mi := MeshInstance3D.new()
	mi.mesh = ThemeKit.compose([[ThemeKit.sphere(0.06, 0.3, 6), ThemeKit.xf(Vector3.ZERO, Vector3(90, 0, 0)), skin],
		[ThemeKit.sphere(0.045), ThemeKit.xf(Vector3(0, 0.01, -0.17)), skin],
		[ThemeKit.cone(0.025, 0.0, 0.3, 4), ThemeKit.xf(Vector3(0, 0, 0.3), Vector3(90, 0, 0)), skin]])
	mi.scale = Vector3.ONE * 2.0
	root.add_child(mi)
	return root
