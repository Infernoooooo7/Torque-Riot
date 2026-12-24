extends "res://src/redline/world/glacier_pass.gd"
## Glacier Pass round a RIOT arena (2.1): the car park and helipad at the top of the pass. South lies the
## lake with the sun on it; firs, chalets and rock walls stand on the other sides, a cable car overhead.

const LAKE := -13.0  ## m below the car park
const LAND := 620.0  ## m: half the ground's size
const CELL_M := 11.0
const SHORE := 12.0
const WOODS := 330.0  ## m from the centre the firs reach

var yard: YardFrame
var _houses: Array[Vector3] = []  ## x, z, radius of what stands there

func raise(frame: YardFrame) -> Dictionary:
	yard = frame
	to_sun = yard.to_sun
	_noise2.seed = 77
	_noise2.frequency = 0.0055
	_noise2.fractal_octaves = 5
	ground_mat = shader("terrain", {"ground_tex": load("res://assets/textures/aerial_grass_rock/aerial_grass_rock_1k_albedo.jpg"),
		"rock_tex": load("res://assets/textures/dark_rock_02/dark_rock_02_1k_albedo.jpg"), "rock_normal": load("res://assets/textures/dark_rock_02/dark_rock_02_1k_normal.jpg"),
		"noise_tex": RedlineWorld.noise_texture(), "ground_a": Color(0.66, 0.8, 0.45), "ground_b": Color(0.42, 0.58, 0.34), "ground_gain": 1.5,
		"rock_tint": Color(0.86, 0.92, 1.0), "rock_gain": 1.9, "snow_line": -2.0, "snow_soft": 14.0, "bands": 0.4})
	tree_mat = shader("tree", {"atlas": load(TREES), "noise_tex": RedlineWorld.noise_texture(), "gain": 1.35, "glow_through": 0.2, "snow": 0.6})
	ground = RedlineTerrain.new(Vector2.ONE * -LAND, Vector2.ONE * LAND * 2.0, CELL_M, _land)
	ground.build(self, ground_mat, LAKE - 5.0, 0.0)
	if yard.track == null:
		yard.lay_ground("asphalt_track", {"marks": 3, "gain": look.road_gain * 1.3, "paint_a": Color(0.85, 0.86, 0.9), "paint_b": Color(0.92, 0.5, 0.03)})
	else:
		yard.lay_ground("snow_02", {"marks": 4, "uv_scale": 0.2, "tint": Color(0.9, 0.95, 1.02), "gain": 0.95})
	for p in yard.taken():
		_houses.append(Vector3(p.x, p.z, 5.0))
	_lake()
	_chalets()
	_woods()
	_pass()
	_cableway(Vector3(yard.half + 70.0, 34.0, yard.half + 20.0), Vector3(-yard.half * 0.4 - 150.0, 112.0, -yard.half - 260.0))
	var far := ground_mat.duplicate() as ShaderMaterial
	for k: Array in [["ground_gain", 0.6], ["rock_gain", 0.8], ["big_rock", 0.13], ["snow_holds", 0.3], ["snow_drifts", 1.1], ["snow_line", 130.0], ["snow_soft", 110.0]]:
		far.set_shader_parameter(k[0], k[1])
	mountains(620.0, 1900.0, -125.0, 125.0, -10.0, 900.0, 3, far, 1.0)
	mountains(1100.0, 2500.0, 125.0, 235.0, -60.0, 760.0, 15, far, 1.0)
	ThemeKit.weather(yard.arena, Vector2(0.14, 0.14), Color(1, 1, 1, 0.85), 16.0, 20.0, BaseMaterial3D.BILLBOARD_ENABLED)
	yard.arena._rain.direction = Vector3(0.9, -0.45, 0.2)
	Audio.play_ambience(SfxSynth.wind_ambience("glacier", 0.8, 560.0))
	return yard.finish()

func gap(p: Vector3, reach: float = 80.0, _over: float = INF) -> float:
	return yard.gap(p, reach)

func _open_side(z_axis: Vector3) -> bool:
	return yard.track == null and z_axis.z > 0.5

func _ashore(x: float, z: float) -> float:
	return yard.half + SHORE - z + 8.0 * sin(x * 0.034) + 4.0 * sin(x * 0.09 + 2.0) + maxf(0.0, absf(x) - yard.half - 20.0) * 0.5

func _land(x: float, z: float) -> float:
	var out := maxf(absf(x), absf(z)) - yard.half
	if out < -CELL_M * 1.5:
		return -60.0
	var n := _noise2.get_noise_2d(x, z)
	var d := _ashore(x, z)
	var steep := lerpf(0.16, 0.46, smoothstep(40.0, -80.0, z))
	var rise := clampf(out - 6.0, 0.0, 420.0) * steep + n * 26.0 * smoothstep(14.0, 110.0, out)
	return lerpf(LAKE - 12.0, -0.12 + rise, smoothstep(-8.0, 9.0, d + n * 7.0))

func _lake() -> void:
	var water := shader("water", {"noise_tex": RedlineWorld.noise_texture(), "deep": Color(0.0, 0.1, 0.13), "shallow": Color(0.02, 0.32, 0.34),
		"ripple": 0.22, "scale": 0.03, "sun_dir": to_sun, "sun_color": Color(1.0, 0.95, 0.85), "glitter": 2.5})
	var plane := PlaneMesh.new()
	plane.size = Vector2(2600, 2200)
	plane.subdivide_width = 4
	plane.subdivide_depth = 4
	add_mesh(plane, water, "Lake").position = Vector3(0, LAKE, yard.half + 1100.0 - 30.0)

func _taken_at(p: Vector3, r: float) -> bool:
	for q in _houses:
		if Vector2(q.x - p.x, q.y - p.z).length() < q.z + r:
			return true
	return false

func _height(p: Vector3) -> float:
	return -0.1 if yard.beyond(p) < 0.0 else ground.at(p.x, p.z)

func _chalets() -> void:
	var xf: Array[Transform3D] = []
	var col := PackedColorArray()
	var dat := PackedColorArray()
	var roofs: Array[Transform3D] = []
	for k in 700:
		if xf.size() >= 34:
			break
		var run: Array[Transform3D] = yard.fronts[rng.randi() % yard.fronts.size()]
		var f := run[rng.randi() % run.size()]
		var p := f.origin + f.basis.z * rng.randf_range(9.0, 14.0 if k < 200 else 60.0)
		if yard.gap(p, 40.0) < 8.0 or _ashore(p.x, p.z) < 14.0 or _taken_at(p, 9.0) or yard.beyond(p) > 0.0 and ground.normal(p.x, p.z).y < 0.84:
			continue
		_houses.append(Vector3(p.x, p.z, 9.0))
		var w := rng.randf_range(9.0, 13.5)
		var d := rng.randf_range(8.0, 10.5)
		var h := rng.randf_range(5.6, 8.6)
		var g := _height(p)
		var b := f.basis * Basis(Vector3.UP, rng.randf_range(-0.25, 0.25) + (PI * 0.5 if k % 2 == 0 else 0.0))
		xf.append(Transform3D(b * Basis.from_scale(Vector3(w, h + 2.0, d)), Vector3(p.x, g - 2.0, p.z)))
		col.append(Color(0.34, 0.19, 0.1).lerp(Color(0.5, 0.33, 0.2), rng.randf()))
		dat.append(Color(rng.randf(), rng.randf(), 0.75, 0))
		roofs.append(Transform3D(b * Basis.from_scale(Vector3(w + 2.6, 3.4, d + 3.0)), Vector3(p.x, g + h - 0.15, p.z)))
		yard.mirror(p, w, 0.0, h, Color(0.3, 0.18, 0.1))
	_flush_chalets(xf, col, dat, roofs)

func _woods() -> void:
	for run: Array[Transform3D] in yard.fronts:
		for f in run:
			for row in 3:
				if rng.randf() < 0.45:
					continue
				var p := f.origin + f.basis.z * (3.0 + row * 7.0 + rng.randf_range(-0.6, 5.0)) + f.basis.x * rng.randf_range(-1.0, 1.0)
				if yard.gap(p, 20.0) < 2.4 or _ashore(p.x, p.z) < 8.0 or _taken_at(p, 2.2):
					continue
				p.y = _height(p) - 0.3
				tree("fir_a" if rng.randf() < 0.55 else "fir_b", p, rng.randf_range(0.6, 1.2), Color(0.82, 0.95, 0.88), false)
				if row == 0:
					yard.mirror(f.origin, 5.0, 0.0, rng.randf_range(8.0, 14.0), Color(0.05, 0.09, 0.08))
	for _k in 3600:
		var p := Vector3(rng.randf_range(-WOODS, WOODS), 0.0, rng.randf_range(-WOODS, WOODS))
		if yard.gap(p, 30.0) < 22.0 or _ashore(p.x, p.z) < 8.0 or _noise2.get_noise_2d(p.x * 1.7 - 300.0, p.z * 1.7) < -0.12 or _taken_at(p, 2.0):
			continue
		if yard.beyond(p) > 0.0 and ground.normal(p.x, p.z).y < 0.7:
			continue
		p.y = _height(p) - 0.3
		tree("fir_a" if rng.randf() < 0.6 else "fir_b", p, rng.randf_range(0.8, 1.5), Color(0.75, 0.9, 0.88), false)
	flush_trees(620.0, 2)

## The arena's walls, cover, ramps and corner posts, dressed for the pass.
func _pass() -> void:
	ThemeKit.reskin(yard.arena, "Wall", ThemeKit.pbr("concrete_block_wall", 0.35, Color(0.9, 0.93, 1.0), 0.85))
	ThemeKit.reskin(yard.arena, "Ramp", ThemeKit.pbr("snow_02", 0.5, Color(0.9, 0.95, 1.0), 0.7))
	if yard.track == null:
		for b in ThemeKit.bodies(yard.arena, "Wall"):
			var size := ThemeKit.hide_box(b)
			var long := maxf(size.x, size.z)
			var mi := YardFrame.dress_body(b, _guard_rail(long, size.y) if _open_side(b.position.normalized()) else _snow_wall(long, size.y), "PassWall")
			mi.basis = Basis(Vector3.UP, PI * 0.5) if size.z > size.x else Basis.IDENTITY
	var logs := _log_stack()
	for b in ThemeKit.bodies(yard.arena, "Container"):
		YardFrame.dress_body(b, logs, "LogStack")
	var steel := Color(0.3, 0.32, 0.35, 0.5)
	for b in ThemeKit.bodies(yard.arena, "FloodPole"):
		var high := ThemeKit.hide_box(b).y
		var parts: Array = [[RedlineKit.tube(0.18, 0.12, high, 8), Transform3D(), steel, 0.0, 0.5], [RedlineKit.tube(0.6, 0.34, 0.6, 8), RedlineKit.at(0, 0.3 - high * 0.5, 0), Color(0.88, 0.92, 1.0, 0.8)]]
		for k in 5:  # snow stake bands
			parts.append([RedlineKit.tube(0.2, 0.2, 0.5, 8), RedlineKit.at(0, k * 1.0 - high * 0.5 + 1.2, 0), Color(0.85, 0.08, 0.04, 0.6) if k % 2 == 0 else Color(0.92, 0.92, 0.94, 0.6)])
		for k in 2:
			var a := Basis(Vector3.UP, k * PI + PI * 0.25)
			parts.append([RedlineKit.box(Vector3(1.3, 0.24, 0.5)), Transform3D(a, a * Vector3(0.7, high * 0.5, 0)), steel, 0.0, 0.5])
			parts.append([RedlineKit.box(Vector3(1.1, 0.05, 0.4)), Transform3D(a, a * Vector3(0.7, high * 0.5 - 0.14, 0)), Color(1.0, 0.88, 0.66, 0.3), 2.4])
		YardFrame.dress_body(b, RedlineKit.build(parts), "PassLamp")
		yard.lamp(b.position + Vector3.UP * (high * 0.5 - 0.4), look.lamp_color, 0.7, 14.0)

## Concrete blocks under a bank of ploughed snow. Along x, centred.
static func _snow_wall(long: float, high: float) -> ArrayMesh:
	var con := Color(0.42, 0.43, 0.45, 0.9)
	var snow := Color(0.86, 0.91, 1.0, 0.8)
	var parts: Array = [[RedlineKit.box(Vector3(long, high - 0.5, 0.8)), RedlineKit.at(0, -0.25, 0), con]]
	var n := int(long / 2.6)
	var lump := ThemeKit.sphere(1.0, -1.0, 7)
	for k in n:
		var x := (k + 0.5) / n * long - long * 0.5
		var u := 0.5 + 0.5 * sin(k * 2.4)
		parts.append([lump, RedlineKit.at(x, high * 0.5 - 0.45, 0, Basis.from_scale(Vector3(1.9, 0.38 + u * 0.22, 0.75))), snow])
		if k % 2 == 0:
			parts.append([RedlineKit.box(Vector3(0.07, high - 0.6, 0.86)), RedlineKit.at(x, -0.25, 0), con.darkened(0.45)])
		if k % 3 != 1:
			parts.append([lump, RedlineKit.at(x, -high * 0.5, 0, Basis.from_scale(Vector3(2.0, 0.35 + u * 0.4, 0.95))), snow])
	for z: float in [-0.42, 0.42]:
		parts.append([RedlineKit.box(Vector3(long, 0.22, 0.03)), RedlineKit.at(0, 0.1, z), Color(0.85, 0.3, 0.03, 0.6)])
	return RedlineKit.build(parts)

static func _guard_rail(long: float, high: float) -> ArrayMesh:
	var steel := Color(0.55, 0.57, 0.6, 0.4)
	var y0 := -high * 0.5
	var parts: Array = [[RedlineKit.box(Vector3(long, 0.35, 0.8)), RedlineKit.at(0, y0 + 0.17, 0), Color(0.86, 0.91, 1.0, 0.8)]]
	for y: float in [0.62, 0.95]:
		parts.append([RedlineKit.box(Vector3(long, 0.22, 0.1)), RedlineKit.at(0, y0 + y, 0), steel, 0.0, 0.6])
	for y: float in [1.6, high - 0.05]:
		parts.append([RedlineKit.box(Vector3(long, 0.05, 0.05)), RedlineKit.at(0, y0 + y, 0), steel, 0.0, 0.6])
	var n := int(long / 4.0)
	for k in n + 1:
		var x := (float(k) / n - 0.5) * (long - 0.3)
		parts.append([RedlineKit.box(Vector3(0.12, high, 0.14)), RedlineKit.at(x, 0, 0), steel, 0.0, 0.6])
		parts.append([RedlineKit.box(Vector3(0.14, 0.4, 0.16)), RedlineKit.at(x, high * 0.5 - 0.3, 0), Color(0.88, 0.1, 0.04, 0.5)])
	return RedlineKit.build(parts)

## Felled firs stacked in a cover box, snow on top.
static func _log_stack() -> ArrayMesh:
	var bark := Color(0.2, 0.12, 0.07, 0.95)
	var cut := Color(0.66, 0.46, 0.26, 0.85)
	var lie := Basis(Vector3.BACK, PI * 0.5)
	var parts: Array = [[RedlineKit.box(Vector3(5.6, 2.1, 1.9)), RedlineKit.at(0, -0.2, 0), bark.darkened(0.5)]]
	for row in 4:
		for k in (4 if row % 2 == 0 else 3):
			var z := (k - (1.5 if row % 2 == 0 else 1.0)) * 0.6
			var y := -0.98 + row * 0.56
			var c := bark.lightened(0.05 * ((row * 3 + k * 5) % 4))
			parts.append([RedlineKit.tube(0.31, 0.29, 5.95, 8), Transform3D(lie, Vector3(0, y, z)), c])
			parts.append([RedlineKit.tube(0.24, 0.24, 6.04, 8), Transform3D(lie, Vector3(0, y, z)), cut])
	for x: float in [-2.2, 2.2]:
		for z: float in [-1.15, 1.15]:
			parts.append([RedlineKit.box(Vector3(0.12, 2.6, 0.12)), RedlineKit.at(x, 0, z), Color(0.3, 0.32, 0.35, 0.5), 0.0, 0.5])
	for k in 5:
		parts.append([ThemeKit.sphere(1.0, -1.0, 7), RedlineKit.at(-2.3 + k * 1.15, 0.98, 0, Basis.from_scale(Vector3(0.95, 0.3, 0.95))), Color(0.88, 0.93, 1.0, 0.8)])
	return RedlineKit.build(parts)
