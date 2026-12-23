extends RefCounted
## Scrapyard: a junkyard at sunset. Muddy ground, walls of rusted sheet, cover made of stacks of
## crushed cars, electromagnet crane towers on the corners. Around it: mountains of scrap, tyre piles,
## a big magnet crane swinging a wreck, burning barrels, crows overhead and a junkyard dog on patrol.
## Shifts: STORM, SMOKE, CAR DROP.

const SEED := 127
const HEAPS := 16
const TYRES := 20
const WRECKS := 420
const WRECKS_TRACK := 170  ## round a circuit, which has more of its own to draw
const WRECK_HIGH := 0.95  ## m a wreck adds to a stack
const FIRES := 6
const CAR_COLORS: Array[Color] = [Color(0.6, 0.12, 0.1), Color(0.15, 0.3, 0.55), Color(0.7, 0.68, 0.62),
	Color(0.2, 0.4, 0.25), Color(0.75, 0.55, 0.15), Color(0.25, 0.25, 0.28)]
## The country round it, built with REDLINE's tools (2.1; see WildYard).
const WILD := {"floor": "brown_mud_rocks_01", "floor_set": {"uv_scale": 0.26, "bump": 0.9},
	"land": "brown_mud_rocks_01", "rock": "dark_rock_02", "land_set": {"ground_a": Color(0.85, 0.76, 0.6), "ground_b": Color(0.6, 0.62, 0.42), "ground_gain": 1.2, "rock_tint": Color(1.0, 0.82, 0.68), "rock_gain": 1.4},
	"clear": 30.0, "rise": 0.04, "lumps": 24.0, "lump_every": 170.0, "trees_set": {"gain": 1.2, "glow_through": 0.4},
	"woods": [["olive", 110, 36.0, 230.0, 1.0, 1.9, Color(1.0, 0.8, 0.45)], ["cypress_b", 40, 40.0, 220.0, 0.6, 1.0, Color(0.9, 0.75, 0.5)]],
	"ranges": [[430.0, 1100.0, -30.0, 230.0, 6]], "range_set": {"ground_gain": 0.8}}

static func dress(arena: GreyboxArena, theme: MapTheme) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var half := arena.tiles * arena.tile_size * 0.5
	ThemeKit.reskin(arena, "Wall", ThemeKit.pbr("rusty_metal_02", 0.5, Color(0.85, 0.75, 0.7), 0.85))
	ThemeKit.reskin(arena, "Ramp", ThemeKit.pbr("rusty_metal_02", 0.6, Color(0.7, 0.65, 0.62), 0.8))
	for b in ThemeKit.bodies(arena, "Container"):
		_crushed_stack(b, rng)
	for b in ThemeKit.bodies(arena, "FloodPole"):
		_magnet_tower(b)
	var wild := WildYard.new()
	var out := wild.raise(YardFrame.new(arena, theme as RedlineWorldLook, wild), WILD)
	_wrecks(wild, rng)
	_heaps(arena, half, rng, wild)
	_tyres(arena, half, rng)
	_crane(arena, half)
	_fires(arena, half, rng)
	var life := Node3D.new()
	life.name = "YardLife"
	arena.add_child(life)
	for i in 2:
		var crow := _crow()
		crow.name = "Crow%d" % i
		ThemeKit.orbit(life, crow, Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-10, 10)), rng.randf_range(18, 28),
			rng.randf_range(12, 18), 16.0 * (1.0 if i == 0 else -1.0), rng.randf() * TAU, 1.0)
		for s in ["WingL", "WingR"]:
			ThemeKit.flap(crow.get_node(s), "z", 30.0 if s == "WingL" else -30.0, 0.5)
	var dog := _dog()
	dog.name = "Dog"
	ThemeKit.orbit(life, dog, Vector3.ZERO, half * sqrt(2.0) + 4.0, 0.0, 50.0, 0.7)
	for leg in ["LegFL", "LegRR", "LegFR", "LegRL"]:
		ThemeKit.flap(dog.get_node(leg), "x", 28.0 if leg in ["LegFL", "LegRR"] else -28.0, 0.45)
	ThemeKit.weather(arena, Vector2(0.025, 0.7), Color(0.75, 0.75, 0.8, 0.35), 24.0, 4.0)  # storm rain
	Audio.play_ambience(SfxSynth.wind_ambience("scrap", 0.5, 260.0))
	out["life"] = life
	return out

## A crushed car: a flattened, dented slab in a faded colour with dark window strips.
static var _crushed_dark: Material  ## one trim material for every crushed car (1.0.7: 4 draws a stack, was 6)

static func _crushed(c: Color, size: Vector3, rng: RandomNumberGenerator, y: float) -> Array:
	var body := ThemeKit.pbr("rusty_metal_02", 0.9, c.lightened(0.25) * 1.5, 1.0)  # paint over dents and rust
	if _crushed_dark == null:
		_crushed_dark = ThemeKit.flat(Color(0.06, 0.06, 0.07), 0.5)
	var dark := _crushed_dark
	var tilt := Vector3(rng.randf_range(-3, 3), rng.randf_range(-6, 6), rng.randf_range(-4, 4))
	return [[ThemeKit.box(size), ThemeKit.xf(Vector3(rng.randf_range(-0.08, 0.08), y, 0), tilt), body],
		[ThemeKit.box(Vector3(size.x * 0.6, size.y * 0.25, size.z + 0.02)), ThemeKit.xf(Vector3(0, y + size.y * 0.25, 0), tilt), dark]]

## Cover box → a stack of three crushed cars.
static func _crushed_stack(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var parts: Array = []
	var layers := 3
	var h := size.y / layers
	for l in layers:
		parts.append_array(_crushed(CAR_COLORS[rng.randi() % CAR_COLORS.size()], Vector3(size.x - 0.1, h - 0.04, size.z - 0.05),
			rng, -size.y * 0.5 + h * (l + 0.5)))
	var mi := MeshInstance3D.new()
	mi.name = "CrushedStack"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)

## Corner pillar → a lattice tower with an electromagnet hanging off a short jib.
static func _magnet_tower(body: StaticBody3D) -> void:
	var size := ThemeKit.hide_box(body)
	var steel := ThemeKit.flat(Color(0.75, 0.55, 0.15), 0.5, 0.5)
	var dark := ThemeKit.flat(Color(0.12, 0.12, 0.13), 0.5, 0.6)
	var parts: Array = [[ThemeKit.box(Vector3(0.5, size.y + 1.0, 0.5)), ThemeKit.xf(Vector3(0, 0.5, 0)), steel],
		[ThemeKit.box(Vector3(2.4, 0.3, 0.3)), ThemeKit.xf(Vector3(0.9, size.y * 0.5 + 0.8, 0)), steel],
		[ThemeKit.cone(0.02, 0.02, 1.6, 4), ThemeKit.xf(Vector3(1.9, size.y * 0.5 - 0.05, 0)), dark],
		[ThemeKit.cone(0.55, 0.55, 0.3, 14), ThemeKit.xf(Vector3(1.9, size.y * 0.5 - 0.95, 0)), dark]]
	for k in 6:
		parts.append([ThemeKit.box(Vector3(0.7, 0.06, 0.06)), ThemeKit.xf(Vector3(0, -size.y * 0.5 + 1.0 + k * 1.4, 0), Vector3(0, 0, 35)), steel])
	var mi := MeshInstance3D.new()
	mi.name = "MagnetTower"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)

## Mountains of scrap outside the walls.
## Wrecks stacked in rows behind the walls: one mesh, one draw a quarter.
static func _wrecks(wild: WildYard, rng: RandomNumberGenerator) -> void:
	var skin := Color(1, 1, 1, 0.65)
	var dark := Color(0.05, 0.05, 0.055, 0.5)
	var parts: Array = [[RedlineKit.box(Vector3(4.3, 0.5, 1.75)), RedlineKit.at(0, 0.34, 0), skin, 0.0, 0.3],
		[RedlineKit.box(Vector3(3.9, 0.26, 1.6)), RedlineKit.at(0, 0.12, 0), dark],
		[RedlineKit.box(Vector3(2.1, 0.3, 1.5)), RedlineKit.at(-0.2, 0.7, 0, Basis(Vector3.BACK, 0.05)), dark],
		[RedlineKit.box(Vector3(1.7, 0.1, 1.42)), RedlineKit.at(-0.2, 0.88, 0, Basis(Vector3.BACK, 0.07)), skin, 0.0, 0.3],
		[RedlineKit.box(Vector3(1.0, 0.08, 1.66)), RedlineKit.at(1.55, 0.64, 0, Basis(Vector3.BACK, -0.16)), skin, 0.0, 0.3]]
	for x: float in [-1.35, 1.35]:
		for z: float in [-0.86, 0.86]:
			parts.append([RedlineKit.tube(0.33, 0.33, 0.14, 10), RedlineKit.at(x, 0.24, z, Basis(Vector3.RIGHT, PI * 0.5)), dark])
	for z: float in [-0.6, 0.6]:
		parts.append([RedlineKit.box(Vector3(0.05, 0.14, 0.34)), RedlineKit.at(2.16, 0.42, z), Color(0.6, 0.6, 0.58, 0.3), 0.0, 0.5])
	var limit := WRECKS if wild.yard.track == null else WRECKS_TRACK
	var xf: Array[Transform3D] = []
	var col := PackedColorArray()
	for run: Array[Transform3D] in wild.yard.fronts:
		var k := 1
		while k < run.size() and xf.size() < limit:
			var f := run[k]
			k += 3 if rng.randf() < 0.8 else 7
			for row in 2:
				var p := f.origin + f.basis.z * (4.0 + row * 3.4)
				if wild.gap(p, 12.0) < 2.8:
					continue
				for level in rng.randi_range(1, 3 + row * 2):
					var turn := Basis(Vector3.UP, rng.randf_range(-0.12, 0.12) + (PI if rng.randf() < 0.5 else 0.0)) * Basis(Vector3.BACK, rng.randf_range(-0.04, 0.04))
					xf.append(Transform3D(f.basis * turn, p + Vector3.UP * (level * WRECK_HIGH - 0.05)))
					var c: Color = CAR_COLORS[rng.randi() % CAR_COLORS.size()]
					col.append(c.lerp(Color(0.32, 0.17, 0.09), rng.randf_range(0.1, 0.65)))
	wild.scatter("Wrecks", RedlineKit.build(parts), xf, 420.0, col)

static func _heaps(arena: GreyboxArena, half: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var rust := ThemeKit.pbr("rusty_metal_02", 0.3, Color(0.75, 0.6, 0.5), 0.9)
	var heap := ThemeKit.compose([[ThemeKit.sphere(1.0, 0.9, 7), ThemeKit.xf(Vector3.ZERO), rust],
		[ThemeKit.box(Vector3(0.9, 0.3, 0.5)), ThemeKit.xf(Vector3(0.4, 0.4, 0.2), Vector3(20, 30, 10)), ThemeKit.flat(Color(0.5, 0.15, 0.1), 0.7, 0.4)],
		[ThemeKit.box(Vector3(0.7, 0.25, 0.45)), ThemeKit.xf(Vector3(-0.35, 0.35, -0.25), Vector3(-15, 70, 5)), ThemeKit.flat(Color(0.2, 0.3, 0.5), 0.7, 0.4)]])
	var xs: Array = []
	for q in ThemeKit.ring(HEAPS, half + 8.0, half + 40.0, rng):
		var w := rng.randf_range(5.0, 11.0)
		var p := ThemeKit.outside(q, half + w + 1.0)
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 360.0, 0), Vector3(w, rng.randf_range(3.0, 7.0), w * rng.randf_range(0.7, 1.1))))
	ThemeKit.scatter(arena, "ScrapHeaps", heap, wild.settle(xs))

static func _tyres(arena: GreyboxArena, half: float, rng: RandomNumberGenerator) -> void:
	var rubber := ThemeKit.flat(Color(0.05, 0.05, 0.05), 0.85)
	var parts: Array = []
	for k in 5:
		var t := TorusMesh.new()
		t.inner_radius = 0.25
		t.outer_radius = 0.45
		t.rings = 14
		t.ring_segments = 8
		parts.append([t, ThemeKit.xf(Vector3(rng.randf_range(-0.05, 0.05), 0.1 + k * 0.2, 0), Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6))), rubber])
	var pile := ThemeKit.compose(parts)
	var xs: Array = []
	for p in ThemeKit.ring(TYRES, half + 2.0, half + 12.0, rng):
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 360.0, 0), Vector3.ONE * rng.randf_range(0.8, 1.3)))
	ThemeKit.scatter(arena, "TyrePiles", pile, xs)

## A big magnet crane beyond the north wall, swinging a wreck back and forth.
static func _crane(arena: GreyboxArena, half: float) -> void:
	var yellow := ThemeKit.flat(Color(0.85, 0.65, 0.1), 0.5, 0.4)
	var dark := ThemeKit.flat(Color(0.12, 0.12, 0.13), 0.5, 0.6)
	var base := MeshInstance3D.new()
	base.mesh = ThemeKit.compose([[ThemeKit.box(Vector3(4.0, 1.5, 4.0)), ThemeKit.xf(Vector3(0, 0.75, 0)), yellow],
		[ThemeKit.box(Vector3(1.2, 14.0, 1.2)), ThemeKit.xf(Vector3(0, 8.5, 0)), yellow]])
	base.position = Vector3(10, 0, -(half + 18.0))
	arena.add_child(base)
	var arm := Node3D.new()
	arm.name = "MagnetCrane"
	arm.position = base.position + Vector3(0, 15.5, 0)
	arena.add_child(arm)
	var jib := MeshInstance3D.new()
	jib.mesh = ThemeKit.compose([[ThemeKit.box(Vector3(16.0, 0.8, 0.8)), ThemeKit.xf(Vector3(6.0, 0, 0)), yellow],
		[ThemeKit.cone(0.04, 0.04, 6.0, 4), ThemeKit.xf(Vector3(13.0, -3.0, 0)), dark],
		[ThemeKit.cone(1.0, 1.0, 0.4, 16), ThemeKit.xf(Vector3(13.0, -6.2, 0)), dark]])
	arm.add_child(jib)
	var held := MeshInstance3D.new()
	held.name = "HeldWreck"
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 1
	held.mesh = ThemeKit.compose(_crushed(Color(0.55, 0.12, 0.1), Vector3(3.6, 1.0, 1.8), rng, 0.0))
	held.position = Vector3(13.0, -7.0, 0)
	arm.add_child(held)
	var tw := arm.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	tw.tween_property(arm, "rotation:y", deg_to_rad(40.0), 6.0).from(deg_to_rad(-40.0))
	tw.tween_property(arm, "rotation:y", deg_to_rad(-40.0), 6.0)

## Burning oil drums around the yard: flames and smoke.
static func _fires(arena: GreyboxArena, half: float, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "BarrelFires"
	arena.add_child(root)
	var drum := ThemeKit.cone(0.32, 0.32, 0.9, 12)
	drum.material = ThemeKit.flat(Color(0.35, 0.2, 0.12), 0.8, 0.4)
	for p in ThemeKit.ring(FIRES, half + 2.0, half + 5.0, rng):
		var mi := MeshInstance3D.new()
		mi.mesh = drum
		mi.position = p + Vector3(0, 0.45, 0)
		root.add_child(mi)
		var fire := CPUParticles3D.new()
		fire.amount = ThemeKit.particles(14)
		fire.lifetime = 0.8
		fire.preprocess = 0.8
		fire.direction = Vector3.UP
		fire.spread = 12.0
		fire.initial_velocity_min = 1.0
		fire.initial_velocity_max = 2.0
		fire.gravity = Vector3.ZERO
		fire.scale_amount_min = 1.0
		fire.scale_amount_max = 1.8
		var q := QuadMesh.new()
		q.size = Vector2(0.35, 0.35)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_texture = HarborLife._puff_texture()
		m.albedo_color = Color(1.0, 0.5, 0.12)
		q.material = m
		fire.mesh = q
		fire.position = p + Vector3(0, 1.0, 0)
		fire.emitting = true
		root.add_child(fire)

static func _crow() -> Node3D:
	var root := Node3D.new()
	var black := ThemeKit.flat(Color(0.04, 0.04, 0.05), 0.6)
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.13, 0.42, 8), ThemeKit.xf(Vector3.ZERO, Vector3(90, 0, 0)), black],
		[ThemeKit.sphere(0.09), ThemeKit.xf(Vector3(0, 0.05, -0.24)), black],
		[ThemeKit.cone(0.035, 0.0, 0.1, 4), ThemeKit.xf(Vector3(0, 0.04, -0.34), Vector3(-90, 0, 0)), black]])
	root.add_child(body)
	for s in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "Wing%s" % ("L" if s < 0 else "R")
		root.add_child(pivot)
		var wing := MeshInstance3D.new()
		wing.mesh = ThemeKit.box(Vector3(0.6, 0.025, 0.22))
		wing.material_override = black
		wing.position = Vector3(s * 0.3, 0, 0)
		pivot.add_child(wing)
	return root

static func _dog() -> Node3D:
	var root := Node3D.new()
	var fur := ThemeKit.flat(Color(0.35, 0.25, 0.15), 0.9)
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.2, 0.8, 8), ThemeKit.xf(Vector3(0, 0.5, 0), Vector3(90, 0, 0)), fur],
		[ThemeKit.sphere(0.15), ThemeKit.xf(Vector3(0, 0.68, -0.45)), fur],
		[ThemeKit.cone(0.07, 0.05, 0.18, 6), ThemeKit.xf(Vector3(0, 0.64, -0.62), Vector3(-90, 0, 0)), fur],
		[ThemeKit.cone(0.04, 0.0, 0.12, 4), ThemeKit.xf(Vector3(-0.08, 0.82, -0.45)), fur],
		[ThemeKit.cone(0.04, 0.0, 0.12, 4), ThemeKit.xf(Vector3(0.08, 0.82, -0.45)), fur],
		[ThemeKit.cone(0.03, 0.02, 0.35, 4), ThemeKit.xf(Vector3(0, 0.62, 0.48), Vector3(50, 0, 0)), fur]])
	root.add_child(body)
	for spec in [["LegFL", -0.1, -0.28], ["LegFR", 0.1, -0.28], ["LegRL", -0.1, 0.28], ["LegRR", 0.1, 0.28]]:
		var pivot := Node3D.new()
		pivot.name = spec[0]
		pivot.position = Vector3(spec[1], 0.42, spec[2])
		root.add_child(pivot)
		var leg := MeshInstance3D.new()
		leg.mesh = ThemeKit.cone(0.04, 0.035, 0.42, 5)
		leg.material_override = fur
		leg.position.y = -0.21
		pivot.add_child(leg)
	return root
