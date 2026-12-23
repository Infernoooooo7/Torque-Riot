extends "res://src/redline/world/costa_alta.gd"
## Costa Alta round a RIOT arena (2.1): the village square on the cliff at golden hour. The west side is
## open to the sea and the low sun; the white town climbs the hill behind the other three.

const SEA := -15.0  ## m: the square stands this high over the water
const TOWN := 330.0  ## m from the centre: the built hill
const LAND := 560.0  ## m: half the ground's size
const CELL_M := 10.0
const SHORE := 13.0  ## m of land beyond the wall on the open side
const AWNINGS: Array[Color] = [Color(0.72, 0.06, 0.05, 0.8), Color(0.02, 0.28, 0.55, 0.8), Color(0.9, 0.6, 0.1, 0.8), Color(0.1, 0.42, 0.25, 0.8)]

var yard: YardFrame

func raise(frame: YardFrame) -> Dictionary:
	yard = frame
	to_sun = yard.to_sun
	_hill.seed = 21
	_hill.frequency = 0.006
	_hill.fractal_octaves = 4
	ground_mat = shader("terrain", {"ground_tex": load("res://assets/textures/aerial_grass_rock/aerial_grass_rock_1k_albedo.jpg"),
		"rock_tex": load("res://assets/textures/sandstone_cracks/sandstone_cracks_1k_albedo.jpg"), "rock_normal": load("res://assets/textures/sandstone_cracks/sandstone_cracks_1k_normal.jpg"),
		"noise_tex": RedlineWorld.noise_texture(), "ground_a": Color(0.95, 0.86, 0.55), "ground_b": Color(0.62, 0.72, 0.42), "ground_gain": 1.9,
		"rock_tint": Color(1.0, 0.84, 0.7), "rock_gain": 0.95, "beach": SEA + 1.5})
	tree_mat = shader("tree", {"atlas": load(TREES), "noise_tex": RedlineWorld.noise_texture(), "gain": 1.5})
	ground = RedlineTerrain.new(Vector2.ONE * -LAND, Vector2.ONE * LAND * 2.0, CELL_M, _land)
	ground.build(self, ground_mat, SEA - 5.0, 0.0)
	if yard.track == null:
		yard.lay_ground("sandstone_cracks", {"marks": 2, "uv_scale": 0.22, "bump": 0.35, "tint": Color(0.94, 0.97, 1.0), "gain": 1.0})
	else:
		yard.lay_ground("aerial_grass_rock", {"marks": 4, "uv_scale": 0.12, "tint": Color(1.0, 0.9, 0.62), "gain": 1.7})
	for p in yard.taken():
		_taken.append(Vector3(p.x, p.z, 5.0))
	_water_at(SEA)
	_shoreline()
	_village()
	_greenery()
	_square()
	_far_off()
	ThemeKit.weather(yard.arena, Vector2(0.02, 0.55), Color(0.85, 0.85, 0.9, 0.35), 24.0, 3.0)
	Audio.play_ambience(SfxSynth.wind_ambience("costa", 0.45, 420.0))
	return yard.finish()

func gap(p: Vector3, reach: float = 80.0, _over: float = INF) -> float:
	return yard.gap(p, reach)

func _open_side(z_axis: Vector3) -> bool:
	return yard.track == null and z_axis.x < -0.5

## Metres of land left towards the sea.
func _ashore(x: float, z: float) -> float:
	return x + yard.half + SHORE + 9.0 * sin(z * 0.031) + 5.0 * sin(z * 0.083 + 1.0) + maxf(0.0, absf(z) - yard.half) * 0.35

func _land(x: float, z: float) -> float:
	var out := maxf(absf(x), absf(z)) - yard.half
	if out < -CELL_M * 1.5:
		return -60.0  # under the arena's own floor
	var d := _ashore(x, z)
	if d < -30.0:
		return SEA - 14.0
	var n := _hill.get_noise_2d(x, z)
	var rise := clampf(out - 5.0, 0.0, 260.0) * lerpf(0.05, 0.2, smoothstep(-60.0, 120.0, x)) + n * 14.0 * smoothstep(12.0, 90.0, out)
	return lerpf(SEA - 12.0, -0.12 + rise, smoothstep(-5.0, 11.0, d + n * 6.0))

func _shoreline() -> void:
	var foam: Array[Transform3D] = []
	for z in range(-460, 470, 13):
		for x in range(-430, 60, 13):
			if absf(_ashore(x, z) + 7.0) < 7.5:
				foam.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(rng.randf_range(12, 24), 1, rng.randf_range(6, 11))), Vector3(x + rng.randf_range(-5, 5), SEA + 0.12, z + rng.randf_range(-5, 5))))
	_surf(foam)

func _free_for(p: Vector3, r: float, wall: float) -> bool:
	return yard.gap(p, 40.0) > wall and _ashore(p.x, p.z) > r + 9.0 and not _clash(p, r)

func _village() -> void:
	# Rows along the walls (or the barriers), shoulder to shoulder in front.
	for run: Array[Transform3D] in yard.fronts:
		if _open_side(run[0].basis.z):
			continue
		for row in (3 if yard.track == null else 1):
			var k := 0
			while k < run.size():
				var f := run[k]
				var w := rng.randf_range(6.5, 11.0)
				var d := rng.randf_range(7.0, 9.5)
				var p := f.origin + f.basis.z * (2.4 + d * 0.5 + row * 12.0 + rng.randf_range(0.0, 1.0 + row))
				var r := maxf(w, d) * 0.55
				k += int((w + rng.randf_range(0.4, 2.5 + row * 2.0)) / YardFrame.STEP) + 1
				if yard.track != null and rng.randf() < 0.45 or not _free_for(p, r, d * 0.5 + 0.8):
					continue
				_taken.append(Vector3(p.x, p.z, r * 0.92))
				var col := WHITES[rng.randi() % 5 if row == 0 else mini(rng.randi() % 7, 4)]
				var h := rng.randf_range(6.0, 11.0) if row == 0 else rng.randf_range(4.0, 8.5)
				_house(p, atan2(f.basis.z.x, f.basis.z.z) + rng.randf_range(-0.06, 0.06) * (1 + row), w, d, h, rng.randf() < 0.55, col)
				if row == 0:
					yard.mirror(f.origin, w, 0.0, h, Color(col.r, col.g, col.b) * 0.8)
	# The church over the roofs, uphill.
	var at := Vector3(yard.half + 46.0, 0.0, -yard.half * 0.35)
	_church(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(at.x, ground.at(at.x, at.z), at.z)))
	_taken.append(Vector3(at.x, at.z, 16.0))
	for _k in 420:
		var p := Vector3(rng.randf_range(-TOWN * 0.5, TOWN), 0.0, rng.randf_range(-TOWN, TOWN))
		if yard.beyond(p) < 30.0 or exp(-Vector2(p.x - yard.half, p.z).length_squared() / 34000.0) < rng.randf() * 0.8 or not _free_for(p, 5.6, 12.0):
			continue
		_taken.append(Vector3(p.x, p.z, 5.6))
		_house(p, rng.randf() * TAU, rng.randf_range(6.5, 10.5), rng.randf_range(6.0, 9.0), rng.randf_range(3.6, 8.0), rng.randf() < 0.6, WHITES[rng.randi() % 5])
	_flush_village()

func _greenery() -> void:
	for run: Array[Transform3D] in yard.fronts:
		for k in range(0, run.size(), 3 if yard.track != null else 5):
			var p := run[k].origin + run[k].basis.z * rng.randf_range(1.6, 2.4)
			if _ashore(p.x, p.z) < 3.0 or yard.gap(p, 10.0) < 1.2 or _clash(p, 0.7) or rng.randf() < 0.25:
				continue
			p.y = ground.at(p.x, p.z) - 0.15 if yard.beyond(p) > 0.0 else -0.1
			tree("cypress_a" if rng.randf() < 0.6 else "cypress_b", p, rng.randf_range(0.55, 0.85), Color(0.85, 0.95, 0.75), false)
	for _k in 2400:
		var p := Vector3(rng.randf_range(-200, 420), 0.0, rng.randf_range(-420, 420))
		if yard.gap(p, 30.0) < 5.0 or _ashore(p.x, p.z) < 6.0 or _clash(p, 1.4) or _hill.get_noise_2d(p.x * 2.3 + 500.0, p.z * 2.3) < -0.1:
			continue
		var over := yard.beyond(p) < 0.0
		if over and rng.randf() < 0.5 or not over and ground.normal(p.x, p.z).y < 0.72:
			continue
		p.y = -0.1 if over else ground.at(p.x, p.z) - 0.1
		var pick := rng.randf()
		if pick < 0.55:
			tree("olive", p, rng.randf_range(1.0, 1.8), Color(0.82, 0.92, 0.72), false)
		elif pick < 0.8:
			tree("cypress_a", p, rng.randf_range(0.5, 0.9), Color(0.85, 0.95, 0.75), false)
		else:
			tree("pine", p, rng.randf_range(0.7, 1.0), Color(0.95, 1.15, 0.8), false)
	flush_trees(520.0, 3)

## The arena's own walls, cover, ramps and corner posts, dressed for the square.
func _square() -> void:
	var plaster := ThemeKit.pbr("concrete_block_wall", 0.3, Color(1.1, 1.05, 0.95), 0.9)
	ThemeKit.reskin(yard.arena, "Wall", plaster)
	ThemeKit.reskin(yard.arena, "Ramp", ThemeKit.pbr("castle_wall_slates", 0.4, Color(1.0, 0.86, 0.7), 0.85))
	if yard.track == null:
		for b in ThemeKit.bodies(yard.arena, "Wall"):
			var size := ThemeKit.hide_box(b)
			var long := maxf(size.x, size.z)
			var mi := YardFrame.dress_body(b, _balustrade(long, size.y) if _open_side(b.position.normalized()) else _garden_wall(long, size.y), "SquareWall")
			mi.basis = Basis(Vector3.UP, PI * 0.5) if size.z > size.x else Basis.IDENTITY
	var i := 0
	for b in ThemeKit.bodies(yard.arena, "Container"):
		YardFrame.dress_body(b, _stall(AWNINGS[i % 4]), "MarketStall")
		i += 1
	var iron := Color(0.08, 0.08, 0.09, 0.5)
	var posts: Array[Vector3] = []
	for b in ThemeKit.bodies(yard.arena, "FloodPole"):
		var high := ThemeKit.hide_box(b).y
		posts.append(b.position)
		var parts: Array = [[RedlineKit.tube(0.42, 0.3, 1.1, 8), RedlineKit.at(0, 0.55 - high * 0.5, 0), Color(0.62, 0.5, 0.38, 0.9)], [RedlineKit.tube(0.14, 0.09, high, 8), Transform3D(), iron, 0.0, 0.4]]
		for k in 4:
			var a := Basis(Vector3.UP, k * PI * 0.5)
			parts.append([RedlineKit.box(Vector3(1.2, 0.07, 0.07)), Transform3D(a, a * Vector3(0.6, high * 0.5 - 1.6, 0)), iron, 0.0, 0.4])
			parts.append([ThemeKit.sphere(0.26, -1.0, 8), RedlineKit.at((a * Vector3(1.2, 0, 0)).x, high * 0.5 - 1.95, (a * Vector3(1.2, 0, 0)).z), Color(1.0, 0.82, 0.55, 0.3), 2.2])
		YardFrame.dress_body(b, RedlineKit.build(parts), "Lantern")
		yard.lamp(b.position + Vector3.UP * (high * 0.5 - 1.9), look.lamp_color, 0.8, 14.0)
	if yard.track == null and posts.size() == 4:
		var hung: Array[Transform3D] = []
		for k in 4:
			var a := posts[k] + Vector3.UP * 4.3
			var c := posts[(k + 1) % 4] + Vector3.UP * 4.3
			for part in 4:  # strung in four swags, so it stays high over the cars
				var u := a.lerp(c, (part + 0.5) / 4.0)
				var along := (c - a) / 8.0
				hung.append(Transform3D(Basis(along, Vector3.UP * 0.7, along.normalized().cross(Vector3.UP)), u))
		scatter("Bunting", _bunting(), hung, 260.0)

## Whitewashed wall with a tiled top, piers and flower boxes. Runs along x, centred.
static func _garden_wall(long: float, high: float) -> ArrayMesh:
	var white := Color(0.62, 0.59, 0.53, 0.9)
	var parts: Array = [[RedlineKit.box(Vector3(long, high, 0.8)), Transform3D(), white], [RedlineKit.box(Vector3(long, 0.5, 0.98)), RedlineKit.at(0, 0.25 - high * 0.5, 0), Color(0.5, 0.4, 0.31, 0.95)],
		[RedlineKit.box(Vector3(long, 0.16, 1.25)), RedlineKit.at(0, high * 0.5, 0), TILE]]
	var n := int(long / 8.0)
	var blooms: Array[Color] = [Color(0.72, 0.04, 0.22, 0.9), Color(0.85, 0.2, 0.05, 0.9), Color(0.55, 0.08, 0.5, 0.9)]
	for k in n:
		var x := (float(k) + 0.5) / n * long - long * 0.5
		parts.append([RedlineKit.box(Vector3(0.9, high + 0.3, 1.1)), RedlineKit.at(x, 0.1, 0), white.lightened(0.1)])
		parts.append([RedlineKit.box(Vector3(1.1, 0.14, 1.35)), RedlineKit.at(x, high * 0.5 + 0.28, 0), TILE])
		for z: float in [-0.5, 0.5]:
			parts.append([RedlineKit.box(Vector3(2.6, 0.24, 0.26)), RedlineKit.at(x + 3.6, 0.45, z), Color(0.42, 0.2, 0.1, 0.9)])
			parts.append([ThemeKit.sphere(1.0, -1.0, 6), RedlineKit.at(x + 3.6, 0.6, z, Basis.from_scale(Vector3(1.25, 0.26, 0.24))), blooms[k % 3]])
	return RedlineKit.build(parts)

## Low stone balustrade on the sea side.
static func _balustrade(long: float, high: float) -> ArrayMesh:
	var stone := Color(0.68, 0.6, 0.49, 0.9)
	var top := 1.15
	var y0 := -high * 0.5
	var parts: Array = [[RedlineKit.box(Vector3(long, 0.4, 0.8)), RedlineKit.at(0, y0 + 0.2, 0), stone], [RedlineKit.box(Vector3(long, 0.18, 0.7)), RedlineKit.at(0, y0 + top, 0), stone.lightened(0.12)]]
	var n := int(long / 1.1)
	for k in n:
		parts.append([RedlineKit.tube(0.15, 0.11, top - 0.5, 5), RedlineKit.at((k + 0.5) / n * long - long * 0.5, y0 + 0.4 + (top - 0.5) * 0.5, 0), stone])
	for k in int(long / 13.0) + 1:
		var x := (float(k) / int(long / 13.0) - 0.5) * (long - 0.9)
		parts.append([RedlineKit.box(Vector3(0.8, top + 0.3, 0.9)), RedlineKit.at(x, y0 + (top + 0.3) * 0.5, 0), stone.lightened(0.06)])
		parts.append([RedlineKit.tube(0.05, 0.04, high - top, 5), RedlineKit.at(x, y0 + (high + top) * 0.5, 0), Color(0.12, 0.12, 0.13, 0.5)])
	for y: float in [high * 0.5 - 0.04, high * 0.5 - 0.65]:  # the rail that stops the cars
		parts.append([RedlineKit.box(Vector3(long, 0.06, 0.06)), RedlineKit.at(0, y, 0), Color(0.12, 0.12, 0.13, 0.5)])
	return RedlineKit.build(parts)

## A market stall filling a cover box: counters of fruit on both sides under a striped awning.
static func _stall(c: Color) -> ArrayMesh:
	var wood := Color(0.36, 0.21, 0.11, 0.85)
	var cream := Color(0.88, 0.84, 0.74, 0.85)
	var parts: Array = [[RedlineKit.box(Vector3(5.9, 2.0, 1.5)), RedlineKit.at(0, -0.3, 0), Color(0.7, 0.64, 0.54, 0.9)]]
	for z: float in [-1.0, 1.0]:
		parts.append([RedlineKit.box(Vector3(5.9, 0.95, 0.42)), RedlineKit.at(0, -0.82, z * 0.95), wood])
		var fruit: Array[Color] = [Color(0.85, 0.32, 0.03, 0.6), Color(0.75, 0.66, 0.05, 0.6), Color(0.55, 0.05, 0.05, 0.5), Color(0.2, 0.4, 0.08, 0.7), Color(0.28, 0.05, 0.2, 0.5)]
		for k in 5:
			parts.append([RedlineKit.box(Vector3(1.04, 0.2, 0.42)), RedlineKit.at(-2.32 + k * 1.16, -0.26, z * 0.97, Basis(Vector3.RIGHT, z * 0.3)), fruit[k]])
		for k in 10:
			parts.append([RedlineKit.box(Vector3(0.61, 0.05, 1.3)), RedlineKit.at(-2.75 + k * 0.61, 1.02, z * 0.6, Basis(Vector3.RIGHT, z * 0.32)), c if k % 2 == 0 else cream, 0.08])
			parts.append([RedlineKit.box(Vector3(0.61, 0.24, 0.04)), RedlineKit.at(-2.75 + k * 0.61, 0.72, z * 1.2), c if k % 2 == 0 else cream, 0.08])
		for x: float in [-1.0, 1.0]:
			parts.append([RedlineKit.box(Vector3(0.09, 2.2, 0.09)), RedlineKit.at(x * 2.95, -0.2, z * 1.14), wood])
	return RedlineKit.build(parts)

func _far_off() -> void:
	var boats: Array[Transform3D] = []
	for _k in 34:
		var p := Vector3(rng.randf_range(-1150, -yard.half - 90.0), SEA - 0.2, rng.randf_range(-700, 700))
		boats.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, 0.08) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.9, 1.8)), p))
	scatter("Boats", _boat(), boats, 0.0)
	_lighthouse(Vector3(-yard.half - 120.0, SEA, -yard.half * 1.5))
	_balloons([[-yard.half - 90.0, 40.0, 62.0, 0.03], [yard.half + 60.0, 90.0, 95.0, 0.58], [-60.0, yard.half + 110.0, 80.0, 0.95], [40.0, -yard.half - 130.0, 88.0, 0.12], [-yard.half - 230.0, -90.0, 110.0, 0.5]])
	var far := ground_mat.duplicate() as ShaderMaterial
	for k: Array in [["ground_a", Color(0.42, 0.45, 0.4)], ["ground_b", Color(0.3, 0.38, 0.32)], ["rock_gain", 0.8], ["bands", 0.35]]:
		far.set_shader_parameter(k[0], k[1])
	mountains(700.0, 2000.0, 10.0, 170.0, -30.0, 560.0, 5, far, 1.3)
	mountains(1700.0, 2500.0, 215.0, 250.0, -40.0, 240.0, 9, far, 1.0)
