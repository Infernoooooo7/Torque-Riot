extends RefCounted
## Underwater Ground: the arena sits on a coral reef inside a giant air bubble. Inside: coral-sand floor
## with dancing caustics, reef-rock walls, brain-coral cover, branching coral spires on the corners.
## Outside the bubble: the open ocean: kelp forest, reef mounds, schools of fish wheeling past, sharks
## and a manta ray circling, a sea turtle, columns of rising bubbles. Weather shift = the bubble leaks.

const SEED := 67
const KELP_COUNT := 90
const REEF_COUNT := 36
const FISH_PER_SCHOOL := 28
const BUBBLE_COUNT := 160
const BUBBLE_MARGIN := 1.12  ## bubble radius over the arena's corner distance
## The country round it, built with REDLINE's tools (2.1; see WildYard).
const WILD := {"floor": "coral_gravel", "floor_set": {"uv_scale": 0.24, "bump": 0.9},
	"land": "coral_gravel", "rock": "mossy_rock", "land_set": {"ground_a": Color(0.9, 0.95, 0.8), "ground_b": Color(0.7, 0.62, 0.7), "ground_gain": 1.1, "rock_tint": Color(0.7, 0.9, 1.0), "rock_gain": 1.2},
	"clear": 36.0, "rise": 0.12, "lumps": 60.0, "lump_every": 90.0}

static func dress(arena: GreyboxArena, theme: MapTheme) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var half := arena.tiles * arena.tile_size * 0.5
	var radius := half * sqrt(2.0) * BUBBLE_MARGIN
	var reef_rock := ThemeKit.pbr("coral_gravel", 0.5, Color(0.72, 0.62, 0.7), 0.9)
	ThemeKit.reskin(arena, "Wall", reef_rock)
	ThemeKit.reskin(arena, "Ramp", ThemeKit.pbr("coral_gravel", 0.6, Color(0.8, 0.72, 0.62), 0.9))
	for b in ThemeKit.bodies(arena, "Container"):
		_coral_head(b, rng)
	for b in ThemeKit.bodies(arena, "FloodPole"):
		_coral_spire(b, rng)
	var wild := WildYard.new()
	var out := wild.raise(YardFrame.new(arena, theme as RedlineWorldLook, wild), WILD)
	_bubble(arena, radius)
	_caustics(arena, half)
	_kelp(arena, radius, rng, wild)
	_reef(arena, radius, rng, wild)
	_rising_bubbles(arena, radius)
	var life := Node3D.new()
	life.name = "SeaLife"
	arena.add_child(life)
	var fish_cols: Array = [Color(1.0, 0.55, 0.1), Color(0.95, 0.9, 0.2), Color(0.35, 0.7, 1.0)]
	for i in 3:
		var school := _school(fish_cols[i], rng)
		school.name = "FishSchool%d" % i
		ThemeKit.orbit(life, school, Vector3.ZERO, radius + rng.randf_range(6, 16), rng.randf_range(4, 14),
			rng.randf_range(30, 45) * (1.0 if i % 2 == 0 else -1.0), rng.randf() * TAU, 1.5)
	for i in 2:
		var shark := _shark()
		shark.name = "Shark%d" % i
		ThemeKit.orbit(life, shark, Vector3.ZERO, radius + 8.0 + i * 6.0, 6.0 + i * 5.0, 40.0 * (1.0 if i == 0 else -1.0),
			i * PI, 1.0)
		ThemeKit.flap(shark.get_node("Tail"), "y", 22.0, 1.1)
	var manta := _manta()
	manta.name = "MantaRay"
	ThemeKit.orbit(life, manta, Vector3.ZERO, radius + 12.0, 22.0, 60.0, 1.0, 2.0)
	for s in ["WingL", "WingR"]:
		ThemeKit.flap(manta.get_node(s), "z", 25.0 if s == "WingL" else -25.0, 2.6)
	var turtle := _turtle()
	turtle.name = "SeaTurtle"
	ThemeKit.orbit(life, turtle, Vector3(10, 0, -6), radius + 4.0, 9.0, -75.0, 2.0, 1.0)
	for s in ["FlipL", "FlipR"]:
		ThemeKit.flap(turtle.get_node(s), "z", 30.0 if s == "FlipL" else -30.0, 1.8)
	# Bubble leak: water streams in from the roof.
	ThemeKit.weather(arena, Vector2(0.03, 0.9), Color(0.6, 0.85, 1.0, 0.4), 20.0, 4.0)
	Audio.play_ambience(SfxSynth.ocean_ambience())
	out["life"] = life
	return out

## The air bubble: a wobbling soap-film sphere, centred under the floor so its wall clears the corners.
static func _bubble(arena: GreyboxArena, radius: float) -> void:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 48
	s.rings = 24
	var m := ShaderMaterial.new()
	m.shader = load("res://src/shaders/bubble.gdshader")
	s.material = m
	var mi := MeshInstance3D.new()
	mi.name = "Bubble"
	mi.mesh = s
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(mi)
	var seam := TorusMesh.new()  # a ring of foam where the bubble wall meets the sea floor
	seam.inner_radius = radius - 0.9
	seam.outer_radius = radius + 0.9
	seam.rings = 64
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.85, 0.97, 1.0)
	fm.emission_enabled = true
	fm.emission = Color(0.5, 0.85, 1.0)
	fm.emission_energy_multiplier = 0.6
	fm.roughness = 0.4
	seam.material = fm
	var sm := MeshInstance3D.new()
	sm.name = "BubbleSeam"
	sm.mesh = seam
	sm.scale = Vector3(1, 0.4, 1)
	arena.add_child(sm)

static func _caustics(arena: GreyboxArena, half: float) -> void:
	var p := PlaneMesh.new()
	p.size = Vector2(half * 2.0, half * 2.0)
	var m := ShaderMaterial.new()
	m.shader = load("res://src/shaders/caustics.gdshader")
	p.material = m
	var mi := MeshInstance3D.new()
	mi.name = "Caustics"
	mi.mesh = p
	mi.position.y = 0.03
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(mi)
	arena._cones.append(mi)  # a full-floor additive layer: preset light_cones (overdraw on low-end)

## Cover box → a brain-coral boulder with sea fans and anemones.
static func _coral_head(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var brain := ThemeKit.flat(Color(0.92, 0.72, 0.5), 0.95)
	var groove := ThemeKit.flat(Color(0.78, 0.55, 0.38), 0.95)
	var parts: Array = [[ThemeKit.box(size * Vector3(1.0, 0.7, 1.0)), ThemeKit.xf(Vector3(0, -size.y * 0.15, 0)), groove]]
	for k in 3:
		parts.append([ThemeKit.sphere(size.z * 0.55, size.y * 0.75, 12),
			ThemeKit.xf(Vector3((k - 1) * size.x * 0.33, size.y * 0.12, 0), Vector3.ZERO, Vector3(size.x / size.z * 0.42, 1, 1)), brain])
	var anem := ThemeKit.flat(Color(0.65, 0.35, 1.0), 0.6, 0.0, 0.4)
	for k in 4:  # glowing anemones on top
		parts.append([ThemeKit.sphere(0.2, 0.26, 8), ThemeKit.xf(Vector3(rng.randf_range(-size.x, size.x) * 0.4, size.y * 0.42, rng.randf_range(-0.3, 0.3))), anem])
	var mi := MeshInstance3D.new()
	mi.name = "CoralHead"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)

## Corner pillar → a tall branching staghorn-coral spire.
static func _coral_spire(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var coral := ThemeKit.flat(Color(0.95, 0.45, 0.3), 0.85)
	var tip := ThemeKit.flat(Color(1.0, 0.8, 0.6), 0.7, 0.0, 0.2)
	var parts: Array = [[ThemeKit.cone(0.9, 0.35, size.y, 9), ThemeKit.xf(Vector3.ZERO), coral]]
	for k in 9:
		var y := rng.randf_range(-size.y * 0.3, size.y * 0.45)
		var yaw := rng.randf() * 360.0
		var b := Basis.from_euler(Vector3(deg_to_rad(rng.randf_range(35, 60)), deg_to_rad(yaw), 0))
		var pos := Vector3(0, y, 0) + b * Vector3(0, 1.0, 0)
		parts.append([ThemeKit.cone(0.22, 0.1, 2.2, 6), Transform3D(b, pos), coral])
		parts.append([ThemeKit.sphere(0.14), ThemeKit.xf(pos + b * Vector3(0, 1.1, 0)), tip])
	var mi := MeshInstance3D.new()
	mi.name = "CoralSpire"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)

## Kelp forest just outside the bubble (vertex-shader sway, one MultiMesh).
static func _kelp(arena: GreyboxArena, radius: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var blade := BoxMesh.new()
	blade.size = Vector3(0.45, 16.0, 0.04)
	blade.subdivide_height = 10
	var m := ShaderMaterial.new()
	m.shader = load("res://src/shaders/kelp.gdshader")
	var xs: Array = []
	for p in ThemeKit.ring(KELP_COUNT, radius + 2.0, radius + 22.0, rng):
		var s := rng.randf_range(0.6, 1.4)
		xs.append(ThemeKit.xf(p + Vector3(0, 8.0 * s, 0), Vector3(0, rng.randf() * 180.0, 0), Vector3(1, s, 1)))
	var mesh := ThemeKit.compose([[blade, ThemeKit.xf(Vector3.ZERO), m], [blade, ThemeKit.xf(Vector3.ZERO, Vector3(0, 90, 0)), m]])
	ThemeKit.scatter(arena, "Kelp", mesh, wild.settle(xs))

## Coral reef mounds on the sea floor around the bubble.
static func _reef(arena: GreyboxArena, radius: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var cols: Array = [Color(0.95, 0.45, 0.3), Color(0.7, 0.35, 0.8), Color(0.95, 0.8, 0.35), Color(0.3, 0.75, 0.7)]
	var parts: Array = [[ThemeKit.sphere(2.2, 2.0, 10), ThemeKit.xf(Vector3.ZERO), ThemeKit.flat(Color(0.75, 0.65, 0.6))]]
	for k in 6:
		var a := TAU * k / 6.0
		parts.append([ThemeKit.cone(0.25, 0.08, 2.0, 6), ThemeKit.xf(Vector3(cos(a) * 1.2, 1.2, sin(a) * 1.2), Vector3(cos(a) * 25.0, 0, sin(a) * 25.0)),
			ThemeKit.flat(cols[k % cols.size()], 0.8)])
		parts.append([ThemeKit.sphere(0.5, 0.6, 8), ThemeKit.xf(Vector3(cos(a + 0.5) * 1.8, 0.6, sin(a + 0.5) * 1.8)),
			ThemeKit.flat(cols[(k + 2) % cols.size()], 0.8)])
	var xs: Array = []
	for p in ThemeKit.ring(REEF_COUNT, radius + 1.0, radius + 26.0, rng):
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 360.0, 0), Vector3.ONE * rng.randf_range(0.7, 1.6)))
	ThemeKit.scatter(arena, "Reef", ThemeKit.compose(parts), wild.settle(xs))

## Columns of air bubbles rising from vents in the sea floor around the dome.
static func _rising_bubbles(arena: GreyboxArena, radius: float) -> void:
	var p := CPUParticles3D.new()
	p.name = "RisingBubbles"
	p.amount = ThemeKit.particles(BUBBLE_COUNT)
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = radius + 10.0
	p.emission_ring_inner_radius = radius + 2.0
	p.emission_ring_height = 0.5
	p.direction = Vector3.UP
	p.spread = 6.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	var q := QuadMesh.new()
	q.size = Vector2(0.25, 0.25)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = HarborLife._puff_texture()
	m.albedo_color = Color(0.85, 0.97, 1.0, 0.7)
	q.material = m
	p.mesh = q
	p.emitting = true
	arena.add_child(p)

# ---------------------------------------------------------------- sea life (low-poly, animated in code)

static func _fish_mesh(c: Color) -> ArrayMesh:
	return ThemeKit.compose([[ThemeKit.sphere(0.12, 0.45, 6), ThemeKit.xf(Vector3.ZERO, Vector3(90, 0, 0)), ThemeKit.flat(c, 0.5)],
		[ThemeKit.box(Vector3(0.02, 0.2, 0.14)), ThemeKit.xf(Vector3(0, 0, 0.26)), ThemeKit.flat(c.darkened(0.3), 0.5)]])

## A school: one MultiMesh of fish packed in a loose ball (the whole ball orbits and bobs).
static func _school(c: Color, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var xs: Array = []
	for i in FISH_PER_SCHOOL:
		var p := Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(-1.0, 1.0), rng.randf_range(-2.4, 2.4))
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf_range(-8, 8), 0), Vector3.ONE * rng.randf_range(0.8, 1.3)))
	ThemeKit.scatter(root, "Fish", _fish_mesh(c), xs)
	return root

static func _shark() -> Node3D:
	var root := Node3D.new()
	var grey := ThemeKit.flat(Color(0.42, 0.48, 0.55), 0.5)
	var belly := ThemeKit.flat(Color(0.85, 0.87, 0.88), 0.5)
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.55, 3.6, 12), ThemeKit.xf(Vector3.ZERO, Vector3(90, 0, 0)), grey],
		[ThemeKit.sphere(0.42, 2.6, 10), ThemeKit.xf(Vector3(0, -0.18, -0.2), Vector3(90, 0, 0)), belly],
		[ThemeKit.cone(0.0, 0.5, 0.9, 4), ThemeKit.xf(Vector3(0, 0.75, 0.1), Vector3(-20, 0, 0), Vector3(0.12, 1, 1)), grey],
		[ThemeKit.box(Vector3(1.0, 0.05, 0.45)), ThemeKit.xf(Vector3(-0.6, -0.2, -0.4), Vector3(0, 20, -20)), grey],
		[ThemeKit.box(Vector3(1.0, 0.05, 0.45)), ThemeKit.xf(Vector3(0.6, -0.2, -0.4), Vector3(0, -20, 20)), grey],
		[ThemeKit.sphere(0.06), ThemeKit.xf(Vector3(-0.3, 0.1, -1.35)), ThemeKit.flat(Color(0.02, 0.02, 0.02))],
		[ThemeKit.sphere(0.06), ThemeKit.xf(Vector3(0.3, 0.1, -1.35)), ThemeKit.flat(Color(0.02, 0.02, 0.02))]])
	root.add_child(body)
	var tail := Node3D.new()
	tail.name = "Tail"
	tail.position = Vector3(0, 0, 1.6)
	root.add_child(tail)
	var tm := MeshInstance3D.new()
	tm.mesh = ThemeKit.compose([[ThemeKit.cone(0.25, 0.08, 0.9, 6), ThemeKit.xf(Vector3(0, 0, 0.4), Vector3(90, 0, 0)), grey],
		[ThemeKit.box(Vector3(0.06, 1.4, 0.5)), ThemeKit.xf(Vector3(0, 0.15, 0.95), Vector3(25, 0, 0)), grey]])
	tail.add_child(tm)
	return root

static func _manta() -> Node3D:
	var root := Node3D.new()
	var top := ThemeKit.flat(Color(0.12, 0.13, 0.16), 0.6)
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.9, 0.5, 10), ThemeKit.xf(Vector3.ZERO, Vector3.ZERO, Vector3(1, 1, 1.6)), top],
		[ThemeKit.cone(0.06, 0.01, 2.4, 4), ThemeKit.xf(Vector3(0, 0, 2.2), Vector3(90, 0, 0)), top],
		[ThemeKit.box(Vector3(0.2, 0.06, 0.6)), ThemeKit.xf(Vector3(-0.45, 0, -1.4)), top],
		[ThemeKit.box(Vector3(0.2, 0.06, 0.6)), ThemeKit.xf(Vector3(0.45, 0, -1.4)), top]])
	root.add_child(body)
	for s in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "Wing%s" % ("L" if s < 0 else "R")
		pivot.position = Vector3(s * 0.7, 0, 0)
		root.add_child(pivot)
		var wing := MeshInstance3D.new()
		wing.mesh = ThemeKit.compose([[ThemeKit.cone(1.0, 0.05, 2.6, 3), ThemeKit.xf(Vector3(s * 1.3, 0, 0), Vector3(0, 0, -s * 90.0), Vector3(1, 1, 0.12)), top]])
		pivot.add_child(wing)
	return root

static func _turtle() -> Node3D:
	var root := Node3D.new()
	var shell := ThemeKit.flat(Color(0.35, 0.3, 0.16), 0.6)
	var skin := ThemeKit.flat(Color(0.5, 0.55, 0.35), 0.7)
	var body := MeshInstance3D.new()
	body.mesh = ThemeKit.compose([[ThemeKit.sphere(0.75, 0.5, 10), ThemeKit.xf(Vector3.ZERO, Vector3.ZERO, Vector3(1, 1, 1.25)), shell],
		[ThemeKit.sphere(0.22), ThemeKit.xf(Vector3(0, 0.02, -1.05)), skin]])
	root.add_child(body)
	for s in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "Flip%s" % ("L" if s < 0 else "R")
		pivot.position = Vector3(s * 0.6, 0, -0.4)
		root.add_child(pivot)
		var flip := MeshInstance3D.new()
		flip.mesh = ThemeKit.box(Vector3(0.9, 0.05, 0.3))
		flip.material_override = skin
		flip.position = Vector3(s * 0.45, 0, 0)
		pivot.add_child(flip)
	return root
