extends "res://src/arena/city/neon_bay_yard.gd"
## Crown City round a RIOT arena (2.2): a sunny plaza among glass towers, its west side open to the river
## and the white bridge. Neon Bay's yard with REDLINE's Crown City materials and landmarks.

const CITY := preload("res://src/redline/world/crown_city.gd")
const HEDGE := Color(0.1, 0.22, 0.05, 0.95)
const STONE := Color(0.72, 0.66, 0.56, 0.85)
const GLASS := Color(0.4, 0.55, 0.64, 0.08)

func raise(frame: YardFrame) -> Dictionary:
	yard = frame
	paint.merge({"ground": Color(0.4, 0.4, 0.39, 0.9), "quay": Color(0.55, 0.52, 0.47, 0.9), "ledge_a": Color(0.5, 0.45, 0.37), "ledge_b": Color(0.6, 0.58, 0.54)}, true)
	sunlit = true
	awnings = CITY.AWNINGS
	awning_dim = 0.0
	facade = shader("facade_day", {"noise_tex": RedlineWorld.noise_texture()})
	signs = shader("sign", {"atlas": load(ATLAS)})
	if yard.track == null:
		yard.lay_ground("asphalt_02", {"marks": 2, "uv_scale": 0.3, "bump": 0.3, "tint": Color(1.0, 0.95, 0.86), "gain": 3.4})
	else:
		yard.lay_ground("aerial_grass_rock", {"marks": 4, "uv_scale": 0.12, "tint": Color(0.8, 0.95, 0.6), "gain": 1.6})
	for p in yard.taken():
		_occ[Vector2i(floori(p.x / OCC), floori(p.z / OCC))] = true
	_ground()
	_landmarks()
	_fronts()
	_blocks()
	_skyline()
	_walls()
	_kiosks()
	_masts()
	_avenue()
	_flush()
	ThemeKit.weather(yard.arena, Vector2(0.02, 0.55), Color(0.85, 0.88, 0.92, 0.35), 24.0, 3.0)
	Audio.play_ambience(SfxSynth.wind_ambience("crown", 0.35, 420.0))
	return yard.finish()

func _open_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1400, 2600)
	var water := shader("water", {"noise_tex": RedlineWorld.noise_texture(), "deep": Color(0.0, 0.08, 0.12), "shallow": Color(0.03, 0.22, 0.27),
		"ripple": 0.35, "scale": 0.05, "sun_dir": yard.to_sun, "sun_color": Color(1.0, 0.9, 0.7), "glitter": 3.0})
	add_mesh(plane, water, "River").position = Vector3(-yard.half - 700.0, WATER_Y, 0)

func _landmarks() -> void:
	var h := yard.half
	var at := Vector3(h + 78.0, GROUND_Y, -h - 62.0)
	add_mesh(CITY.crown_mesh(), null, "CrownTower").position = at
	for x in range(-4, 5):
		for z in range(-4, 5):
			_occ[Vector2i(floori(at.x / OCC) + x, floori(at.z / OCC) + z)] = true
	_river_bridge(Vector3(-h - 20.0, 12.0, -h - 90.0), Vector3(-h - 560.0, 12.0, -h - 30.0))
	# The far bank.
	for k in 46:
		var w := rng.randf_range(24.0, 44.0)
		_tower(Transform3D(Basis(Vector3.UP, 0.1), Vector3(-h - rng.randf_range(600.0, 760.0), WATER_Y, (k - 23) * 34.0)), w, w, rng.randf_range(40.0, 150.0), 0.3)

## White pylons and fans of stays, seen across the water.
func _river_bridge(a: Vector3, b: Vector3) -> void:
	var unit := RedlineKit.box(Vector3.ONE)
	var along := (b - a).normalized()
	var across := along.cross(Vector3.UP)
	var parts: Array = [[unit, Transform3D(Basis(across * 18.0, Vector3.UP * 1.6, (b - a)), (a + b) * 0.5), CITY.WHITE]]
	for u: float in [0.28, 0.72]:
		var foot := a.lerp(b, u)
		var top := foot + Vector3.UP * 74.0
		for side: float in [-1.0, 1.0]:
			parts.append([unit, RedlineKit.beam(foot + across * side * 11.0 - Vector3.UP * 20.0, foot + across * side * 10.5 + Vector3.UP * 14.0, 3.6), CITY.WHITE])
			parts.append([unit, RedlineKit.beam(foot + across * side * 10.5 + Vector3.UP * 14.0, top, 3.0), CITY.WHITE])
			for way: float in [-1.0, 1.0]:
				for k in 10:
					parts.append([unit, RedlineKit.beam(foot + along * way * (18.0 + k * 12.5) + across * side * 9.0, top - Vector3.UP * (22.0 - k * 2.0), 0.3), CITY.WHITE])
	add_mesh(RedlineKit.build(parts), null, "RiverBridge")

func _dress_front(f: Transform3D, w: float) -> void:
	yard.mirror(f.origin, w - 1.0, 4.0, rng.randf_range(20.0, 38.0), Color(0.62, 0.68, 0.74) * 0.6)

func _walls() -> void:
	ThemeKit.reskin(yard.arena, "Wall", ThemeKit.pbr("castle_wall_slates", 0.4, Color(1.0, 0.94, 0.84), 0.9))
	ThemeKit.reskin(yard.arena, "Ramp", ThemeKit.pbr("concrete_block_wall", 0.35, Color(0.85, 0.83, 0.78), 0.8))
	if yard.track != null:
		return
	for b in ThemeKit.bodies(yard.arena, "Wall"):
		if _open_side(b.position.normalized()):
			YardFrame.dress_body(b, _rail(yard.half * 2.0 + 2.0, ThemeKit.hide_box(b).y), "RiverRail")
	var hedge := RedlineKit.build([[RedlineKit.box(Vector3(YardFrame.STEP * 3.0, 0.9, 0.8)), RedlineKit.at(0, 0.45, 0), HEDGE], [RedlineKit.box(Vector3(YardFrame.STEP * 3.0, 0.3, 1.1)), RedlineKit.at(0, 0.0, 0), STONE]])
	var xf: Array[Transform3D] = []
	for run: Array[Transform3D] in yard.fronts:
		if _open_side(run[0].basis.z):
			continue
		var from := int(YardFrame.OVERHANG / YardFrame.STEP) + 1
		for k in range(from, run.size() - from, 3):
			xf.append(run[k].translated(Vector3.UP * yard.arena.wall_height - run[k].basis.z * YardFrame.WALL * 0.5))
	scatter("Hedges", hedge, xf, 0.0)

static func _rail(length: float, high: float) -> ArrayMesh:
	var parts: Array = [[RedlineKit.box(Vector3(0.6, 0.7, length)), RedlineKit.at(0, 0.35 - high * 0.5, 0), STONE], [RedlineKit.box(Vector3(0.24, 0.1, length)), RedlineKit.at(0, high * 0.5 - 0.05, 0), CITY.GOLD, 0.0, 0.9]]
	var n := int(length / 3.0)
	for k in n + 1:
		parts.append([RedlineKit.box(Vector3(0.12, high, 0.12)), RedlineKit.at(0, 0, (float(k) / n - 0.5) * (length - 0.2)), CITY.WHITE])
	for y: float in [1.1, 1.6, 2.1]:
		parts.append([RedlineKit.box(Vector3(0.05, 0.05, length)), RedlineKit.at(0, y - high * 0.5, 0), CITY.WHITE])
	return RedlineKit.build(parts)

## Cover boxes are glass pavilions with a garden on the roof.
func _kiosks() -> void:
	var size := Vector3(6.1, 2.6, 2.44)
	var parts: Array = [[RedlineKit.box(size - Vector3(0.12, 0.3, 0.12)), Transform3D(), GLASS, 0.0, 0.85], [RedlineKit.box(Vector3(size.x, 0.42, size.z)), RedlineKit.at(0, 0.21 - size.y * 0.5, 0), STONE],
		[RedlineKit.box(Vector3(size.x + 0.1, 0.24, size.z + 0.1)), RedlineKit.at(0, size.y * 0.5 - 0.12, 0), CITY.WHITE], [RedlineKit.box(Vector3(size.x - 0.5, 0.3, size.z - 0.5)), RedlineKit.at(0, size.y * 0.5 + 0.12, 0), HEDGE],
		[RedlineKit.box(Vector3(size.x + 0.12, 0.07, size.z + 0.12)), RedlineKit.at(0, size.y * 0.5 - 0.27, 0), CITY.GOLD, 0.0, 0.9]]
	for k in 5:
		for z: float in [-1.0, 1.0]:
			parts.append([RedlineKit.box(Vector3(0.12, size.y, 0.12)), RedlineKit.at((k / 4.0 - 0.5) * (size.x - 0.1), 0, z * (size.z * 0.5 - 0.05)), CITY.WHITE])
	var mesh := RedlineKit.build(parts)
	for b in ThemeKit.bodies(yard.arena, "Container"):
		YardFrame.dress_body(b, mesh, "Pavilion")

func _masts() -> void:
	for b in ThemeKit.bodies(yard.arena, "FloodPole"):
		var high := ThemeKit.hide_box(b).y
		var parts: Array = [[RedlineKit.tube(0.2, 0.1, high + 2.0, 8), RedlineKit.at(0, 1.0, 0), CITY.WHITE], [RedlineKit.tube(0.5, 0.5, 0.5, 10), RedlineKit.at(0, 0.25 - high * 0.5, 0), STONE]]
		for k in 4:
			var a := Basis(Vector3.UP, k * PI * 0.5)
			parts.append([RedlineKit.box(Vector3(2.6, 0.1, 0.12)), Transform3D(a, a * Vector3(1.3, high * 0.5 + 1.8, 0)), CITY.WHITE])
			parts.append([RedlineKit.box(Vector3(0.05, 2.6, 0.9)), Transform3D(a, a * Vector3(0.24, high * 0.5 - 1.2, 0.55)), Color(0.02, 0.2, 0.5, 0.8)])
		YardFrame.dress_body(b, RedlineKit.build(parts), "PlazaLamp")

## Trees and people on the pavement behind the walls.
func _avenue() -> void:
	var trees: Array[Transform3D] = []
	var leaf := PackedColorArray()
	var walkers: Array[Transform3D] = []
	var shirts := PackedColorArray()
	for run: Array[Transform3D] in yard.fronts:
		for k in range(0, run.size(), 2):
			var f := run[k]
			if yard.gap(f.origin + f.basis.z * 1.6, 30.0) < 1.0:
				continue
			if k % 6 == 0:
				var s := rng.randf_range(0.7, 0.92)
				trees.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * s), Vector3(f.origin.x, GROUND_Y, f.origin.z) + f.basis.z * 1.5))
				leaf.append(CITY.LEAVES[rng.randi() % 4] * rng.randf_range(0.85, 1.15))
			elif _open_side(f.basis.z):
				walkers.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(f.origin.x, GROUND_Y, f.origin.z) + f.basis.z * rng.randf_range(1.0, 8.0)))
				shirts.append(Color.from_hsv(rng.randf(), rng.randf_range(0.1, 0.7), rng.randf_range(0.15, 0.8)))
	var m := RedlineOpenWorld.card_mesh("cherry", 3)
	m.surface_set_material(0, shader("tree", {"atlas": load("res://assets/textures/redline/cherry.png"), "noise_tex": RedlineWorld.noise_texture(), "gain": 1.0, "glow_through": 0.5}))
	scatter("Trees", m, trees, 0.0, leaf, [], true, true)
	scatter("People", CITY.person(), walkers, 170.0, shirts, [], true)
