extends RefCounted
## Galactic Arena: a combat ring on a moon base under deep space. Grey regolith floor, armoured
## sci-fi barriers with cyan light strips, glowing alien crystal clusters for cover, energy pylons
## with pulsing cores on the corners, craters and boulders outside. Overhead: the star field,
## milky way and nebulae, a ringed gas giant and its moon (sky shader), a slowly turning asteroid belt,
## a spinning ring station, an orbiting satellite and a comet. Weather shift = meteor shower,
## blackout = eclipse.

const SEED := 79
const ASTEROIDS := 70
const ROCKS := 40
const CRATERS := 18
## The country round it, built with REDLINE's tools (2.1; see WildYard).
const WILD := {"floor": "moon_dusted_01", "floor_set": {"uv_scale": 0.2, "bump": 1.0},
	"land": "moon_dusted_01", "rock": "moon_dusted_01", "land_set": {"ground_gain": 1.25, "rock_gain": 1.25, "bands": 0.35},
	"clear": 40.0, "rise": 0.02, "lumps": 42.0, "lump_every": 130.0,
	"ranges": [[420.0, 1000.0, -30.0, 300.0, 3], [1000.0, 2100.0, -80.0, 620.0, 19]]}

static func dress(arena: GreyboxArena, theme: MapTheme) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var half := arena.tiles * arena.tile_size * 0.5
	var hull := ThemeKit.flat(Color(0.28, 0.3, 0.34), 0.35, 0.8)
	ThemeKit.reskin(arena, "Wall", hull)
	ThemeKit.reskin(arena, "Ramp", ThemeKit.flat(Color(0.36, 0.38, 0.42), 0.45, 0.7))
	_wall_strips(arena)
	for b in ThemeKit.bodies(arena, "Container"):
		_crystals(b, rng)
	for b in ThemeKit.bodies(arena, "FloodPole"):
		_pylon(b)
	var wild := WildYard.new()
	var out := wild.raise(YardFrame.new(arena, theme as RedlineWorldLook, wild), WILD)
	_craters(arena, half, rng, wild)
	_rocks(arena, half, rng, wild)
	_asteroids(arena, rng)
	_station(arena)
	var sky := Node3D.new()
	sky.name = "Orbiters"
	arena.add_child(sky)
	var sat := _satellite()
	sat.name = "Satellite"
	ThemeKit.orbit(sky, sat, Vector3.ZERO, 70.0, 45.0, 50.0, 0.0, 2.0)
	ThemeKit.flap(sat, "z", 8.0, 6.0)  # slow tumble
	var comet := _comet()
	comet.name = "Comet"
	ThemeKit.orbit(sky, comet, Vector3(0, 0, -60), 260.0, 140.0, 240.0, 2.2)
	# Meteor shower: bright streaks raking down at a steep angle.
	ThemeKit.weather(arena, Vector2(0.06, 2.2), Color(1.0, 0.7, 0.35, 0.9), 34.0, 6.0)
	arena._rain.direction = Vector3(0.55, -1.0, 0.25)
	(arena._rain.mesh.material as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	Audio.play_ambience(SfxSynth.space_ambience())
	out["sky"] = sky
	return out

## Cyan light strip along the top edge of every barrier.
static func _wall_strips(arena: GreyboxArena) -> void:
	var glow := ThemeKit.flat(Color(0.3, 0.9, 1.0), 0.3, 0.0, 0.9)
	for b in ThemeKit.bodies(arena, "Wall"):
		var parts: Array = []  # one merged mesh per barrier body (a race track has ~190 boxes a side)
		for c in b.get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
				var size := ((c as CollisionShape3D).shape as BoxShape3D).size
				parts.append([ThemeKit.box(Vector3(size.x + 0.02, 0.06, size.z + 0.02)),
					(c as CollisionShape3D).transform * ThemeKit.xf(Vector3(0, size.y * 0.5 - 0.25, 0)), glow])
		if parts.is_empty():
			continue
		var strip := MeshInstance3D.new()
		strip.name = "WallGlow"
		strip.mesh = ThemeKit.compose(parts)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.add_child(strip)

## Cover box → a cluster of glowing crystal prisms on a rock base.
static func _crystals(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var size := ThemeKit.hide_box(body)
	var rock := ThemeKit.pbr("moon_dusted_01", 0.8, Color(0.6, 0.6, 0.65), 0.95)
	var cols: Array = [Color(0.45, 0.15, 0.95), Color(0.1, 0.7, 0.95), Color(0.85, 0.2, 0.8)]
	var parts: Array = [[ThemeKit.box(Vector3(size.x, size.y * 0.45, size.z)), ThemeKit.xf(Vector3(0, -size.y * 0.275, 0)), rock]]
	var mats: Array = cols.map(func(c: Color) -> Material: return ThemeKit.flat(c, 0.1, 0.4, 0.45))  # one per colour:
	for k in 9:  # compose() makes a surface per material, so shared colours = 4 draws a cluster (was 10, 1.0.7)
		var m: Material = mats[k % mats.size()]
		var h := rng.randf_range(size.y * 0.6, size.y * 1.05)
		var base := Vector3(rng.randf_range(-size.x, size.x) * 0.4, -size.y * 0.05, rng.randf_range(-size.z, size.z) * 0.3)
		var tilt := Vector3(rng.randf_range(-22, 22), rng.randf() * 60.0, rng.randf_range(-22, 22))
		var b := Basis.from_euler(tilt * PI / 180.0)
		parts.append([ThemeKit.cone(rng.randf_range(0.22, 0.38), 0.04, h, 6), Transform3D(b, base + b * Vector3(0, h * 0.5, 0)), m])
	var mi := MeshInstance3D.new()
	mi.name = "Crystal"
	mi.mesh = ThemeKit.compose(parts)
	body.add_child(mi)

## Corner pillar → an energy pylon with a pulsing core.
static func _pylon(body: StaticBody3D) -> void:
	var size := ThemeKit.hide_box(body)
	var metal := ThemeKit.flat(Color(0.22, 0.24, 0.28), 0.3, 0.9)
	var glow := ThemeKit.flat(Color(0.3, 0.9, 1.0), 0.3, 0.0, 2.0)
	var mi := MeshInstance3D.new()
	mi.name = "Pylon"
	mi.mesh = ThemeKit.compose([[ThemeKit.cone(0.9, 0.35, size.y, 8), ThemeKit.xf(Vector3.ZERO), metal],
		[ThemeKit.cone(0.95, 0.95, 0.12, 8), ThemeKit.xf(Vector3(0, -size.y * 0.2, 0)), glow],
		[ThemeKit.cone(0.7, 0.7, 0.12, 8), ThemeKit.xf(Vector3(0, size.y * 0.2, 0)), glow],
		[ThemeKit.cone(0.15, 0.6, 0.8, 8), ThemeKit.xf(Vector3(0, size.y * 0.5 + 0.4, 0)), metal]])
	body.add_child(mi)
	var core := MeshInstance3D.new()
	core.name = "Core"
	core.mesh = ThemeKit.sphere(0.55)
	core.material_override = ThemeKit.flat(Color(0.5, 0.95, 1.0), 0.2, 0.0, 4.0)
	core.position.y = size.y * 0.5 + 1.4
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(core)
	var tw := core.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	tw.tween_property(core, "scale", Vector3.ONE * 1.25, 0.9).from(Vector3.ONE * 0.85)
	tw.tween_property(core, "scale", Vector3.ONE * 0.85, 0.9)
	var light := OmniLight3D.new()
	light.light_color = Color(0.4, 0.9, 1.0)
	light.light_energy = 1.5
	light.omni_range = 9.0
	light.position = core.position
	body.add_child(light)

## Impact craters (visual rims, flat enough to drive over) outside the ring.
static func _craters(arena: GreyboxArena, half: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var rim := TorusMesh.new()
	rim.inner_radius = 0.75
	rim.outer_radius = 1.0
	rim.rings = 24
	rim.ring_segments = 8
	rim.material = ThemeKit.pbr("moon_dusted_01", 0.6, Color(0.75, 0.75, 0.78), 0.95)
	var xs: Array = []
	for q in ThemeKit.ring(CRATERS, half + 4.0, half + 50.0, rng):
		var s := rng.randf_range(3.0, 9.0)
		var p := ThemeKit.outside(q, half + s + 1.0)
		xs.append(ThemeKit.xf(p, Vector3(0, rng.randf() * 180.0, 0), Vector3(s, s * 0.12, s)))
	ThemeKit.scatter(arena, "Craters", rim, wild.settle(xs))

static func _rocks(arena: GreyboxArena, half: float, rng: RandomNumberGenerator, wild: WildYard) -> void:
	var boulder := ThemeKit.sphere(1.0, 1.6, 6)
	boulder.rings = 4
	boulder.material = ThemeKit.pbr("moon_dusted_01", 0.8, Color(0.55, 0.55, 0.58), 0.95)
	var xs: Array = []
	for p in ThemeKit.ring(ROCKS, half + 4.0, half + 40.0, rng):
		xs.append(ThemeKit.xf(p, Vector3(rng.randf() * 40.0, rng.randf() * 360.0, rng.randf() * 40.0),
			Vector3(rng.randf_range(0.8, 3.0), rng.randf_range(0.6, 2.0), rng.randf_range(0.8, 3.0))))
	ThemeKit.scatter(arena, "Rocks", boulder, wild.settle(xs))

## A belt of tumbling rocks wheeling slowly across the sky.
static func _asteroids(arena: GreyboxArena, rng: RandomNumberGenerator) -> void:
	var rock := ThemeKit.sphere(1.0, 1.5, 6)
	rock.rings = 4
	rock.material = ThemeKit.flat(Color(0.45, 0.42, 0.4), 0.9)
	var xs: Array = []
	for i in ASTEROIDS:
		var a := TAU * (float(i) + rng.randf() * 0.5) / ASTEROIDS
		var r := rng.randf_range(110.0, 150.0)
		var p := Vector3(cos(a) * r, 40.0 + sin(a * 3.0) * 12.0 + rng.randf_range(-6, 6), sin(a) * r)
		xs.append(ThemeKit.xf(p, Vector3(rng.randf() * 360.0, rng.randf() * 360.0, 0), Vector3.ONE * rng.randf_range(0.8, 4.5)))
	var belt := ThemeKit.scatter(arena, "Asteroids", rock, xs)
	belt.rotation_degrees.z = 12.0
	belt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tw := belt.create_tween().set_loops()
	tw.tween_property(belt, "rotation:y", TAU, 240.0).from(0.0)

## A far-off ring station, spinning for gravity.
static func _station(arena: GreyboxArena) -> void:
	var white := ThemeKit.flat(Color(0.85, 0.86, 0.9), 0.4, 0.6)
	var panel := ThemeKit.flat(Color(0.1, 0.15, 0.35), 0.2, 0.8, 0.2)
	var light := ThemeKit.flat(Color(1.0, 0.85, 0.5), 0.3, 0.0, 3.0)
	var ring := TorusMesh.new()
	ring.inner_radius = 16.0
	ring.outer_radius = 19.0
	ring.rings = 40
	var parts: Array = [[ring, ThemeKit.xf(Vector3.ZERO), white], [ThemeKit.sphere(4.0, 9.0, 12), ThemeKit.xf(Vector3.ZERO), white]]
	for k in 4:
		parts.append([ThemeKit.cone(0.6, 0.6, 15.0, 6), ThemeKit.xf(Vector3.ZERO, Vector3(90, k * 45.0, 0)), white])
	for k in 12:
		var a := TAU * k / 12.0
		parts.append([ThemeKit.sphere(0.5), ThemeKit.xf(Vector3(cos(a) * 17.5, 1.6, sin(a) * 17.5)), light])
	parts.append([ThemeKit.box(Vector3(30.0, 0.3, 6.0)), ThemeKit.xf(Vector3(0, 9.0, 0)), panel])
	var st := MeshInstance3D.new()
	st.name = "Station"
	st.mesh = ThemeKit.compose(parts)
	st.position = Vector3(-150, 85, -190)
	st.rotation_degrees = Vector3(60, 0, 20)
	st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(st)
	var tw := st.create_tween().set_loops()
	tw.tween_property(st, "rotation:y", TAU, 90.0).from(0.0)

static func _satellite() -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = ThemeKit.compose([[ThemeKit.box(Vector3(1.2, 1.2, 1.8)), ThemeKit.xf(Vector3.ZERO), ThemeKit.flat(Color(0.85, 0.7, 0.3), 0.3, 0.9)],
		[ThemeKit.box(Vector3(5.0, 0.06, 1.4)), ThemeKit.xf(Vector3(-3.4, 0, 0)), ThemeKit.flat(Color(0.12, 0.2, 0.45), 0.2, 0.8)],
		[ThemeKit.box(Vector3(5.0, 0.06, 1.4)), ThemeKit.xf(Vector3(3.4, 0, 0)), ThemeKit.flat(Color(0.12, 0.2, 0.45), 0.2, 0.8)],
		[ThemeKit.cone(0.9, 0.05, 0.6, 10), ThemeKit.xf(Vector3(0, 0, -1.2), Vector3(-90, 0, 0)), ThemeKit.flat(Color(0.9, 0.9, 0.9))],
		[ThemeKit.sphere(0.12), ThemeKit.xf(Vector3(0, 0.7, 0.8)), ThemeKit.flat(Color(1.0, 0.2, 0.2), 0.3, 0.0, 4.0)]])
	root.add_child(mi)
	return root

static func _comet() -> Node3D:
	var root := Node3D.new()
	var head := MeshInstance3D.new()
	head.mesh = ThemeKit.sphere(2.2)
	head.material_override = ThemeKit.flat(Color(0.85, 0.95, 1.0), 0.2, 0.0, 6.0)
	root.add_child(head)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.5, 0.8, 1.0, 0.35)
	var tail := MeshInstance3D.new()
	tail.mesh = ThemeKit.cone(2.0, 0.0, 70.0, 10)
	tail.material_override = m
	tail.rotation_degrees.x = -90.0
	tail.position.z = 35.0  # trails behind the direction of travel
	root.add_child(tail)
	return root
