extends RedlineOpenWorld
## Sakura Heights: a mountain in blossom at first light. Past the temple by the lake, through a tunnel of
## red gates, up between the cherry trees, along a timber gallery and down through tall bamboo.

const BAMBOO := "res://assets/textures/redline/bamboo.png"
const SPRAYS := 11  ## cards of leaves on one bamboo stem
const HALF := Vector2(1700, 1560)
const LAKE_Y := 9.0
const RED := Color(0.78, 0.1, 0.045, 0.45)
const BLACK := Color(0.055, 0.05, 0.055, 0.5)
const SLATE := Color(0.1, 0.115, 0.14, 0.55)
const CREAM := Color(0.82, 0.76, 0.66, 0.95)
const TIMBER := Color(0.2, 0.115, 0.07, 0.85)
const STONE := Color(0.5, 0.49, 0.47, 0.95)
const PINKS: Array[Color] = [Color(1.0, 0.5, 0.64), Color(1.0, 0.6, 0.71), Color(1.0, 0.72, 0.8), Color(0.96, 0.4, 0.55)]
const GATE_EVERY := 8.5  ## m
const GATE_HIGH := 8.8  ## m clear under the lower beam

var _n := FastNoiseLite.new()
var _taken: Array[Vector3] = []

func barrier(i: int, side: float) -> StringName:
	if t.in_piece(i, "viaduct", 6.0):
		return &"railing"
	if t.in_piece(i, "gallery", 4.0):
		return &"none"
	var s := path.dists[i]
	if s > path.length - 110.0 or s < 130.0:
		return &"concrete"
	return &"stone" if t.in_piece(i, "temple") or fposmod(s + side * 60.0, 360.0) > 130.0 else &"rail"

func chevron_color() -> Color:
	return Color(1.0, 0.86, 0.9, 0.4)

func probe_spots() -> PackedFloat32Array:
	var g := def.piece("gates")
	var b := def.piece("bamboo")
	return PackedFloat32Array([(float(g["from"]) + float(g["to"])) * 0.5, (float(b["from"]) + float(b["to"])) * 0.5])

func shape(wx: float, wz: float) -> float:
	var x := wx + def.plan_origin.x
	var z := wz + def.plan_origin.y
	var n := _n.get_noise_2d(x, z)
	var h := lerpf(22.0, 96.0, smoothstep(330.0, -330.0, z)) + n * 26.0
	h += 60.0 * smoothstep(-440.0, -820.0, z) * (0.8 + 0.5 * _n.get_noise_2d(x * 0.5, 40.0))
	var shore := 432.0 + 24.0 * sin(x * 0.011) + 12.0 * n
	h = lerpf(h, -10.0, smoothstep(shore - 14.0, shore + 60.0, z))  # the lake
	return h + 130.0 * smoothstep(820.0, 1300.0, z) + maxf(0.0, absf(x) - 660.0) * 0.12

func rule(i: int) -> Dictionary:
	if t.in_piece(i, "viaduct"):
		return {"clear": 26.0, "up": 0.5, "down": 1.4}
	if t.in_piece(i, "gallery", 4.0):
		return {"roof": 1.0, "up": 1.3, "down": 1.2}
	if t.in_piece(i, "temple"):
		return {"up": 0.35, "down": 0.4}
	return {"up": 0.85, "down": 0.75}

func dress() -> void:
	_n.seed = 21
	_n.frequency = 0.0048
	_n.fractal_octaves = 4
	ground_mat = shader("terrain", {"ground_tex": load("res://assets/textures/aerial_grass_rock/aerial_grass_rock_albedo.jpg"), "ground_normal": load("res://assets/textures/aerial_grass_rock/aerial_grass_rock_normal.jpg"), "ground_orm": load("res://assets/textures/aerial_grass_rock/aerial_grass_rock_orm.jpg"),
		"rock_tex": load("res://assets/textures/dark_rock_02/dark_rock_02_albedo.jpg"), "rock_normal": load("res://assets/textures/dark_rock_02/dark_rock_02_normal.jpg"), "rock_orm": load("res://assets/textures/dark_rock_02/dark_rock_02_orm.jpg"),
		"noise_tex": SurfaceValues.NOISE, "ground_a": Color(0.6, 0.82, 0.36), "ground_b": Color(0.42, 0.62, 0.28), "ground_gain": 1.5,
		"rock_tint": Color(1.0, 0.95, 0.88), "rock_gain": 2.5, "bands": 0.2, "moss": 0.9})
	water_line = LAKE_Y + 0.5
	open_country(HALF, 8.0, shape, rule)
	ground.build(self, ground_mat, -200.0, 0.0)
	verges(func(i: int, _side: float) -> float:
		return 0.0 if t.in_piece(i, "viaduct", 6.0) or t.in_piece(i, "gallery", 3.0) else 13.0)
	_lake()
	_gates(def.piece("gates"))
	viaduct(def.piece("viaduct"), Color(0.55, 0.52, 0.5, 1.0), 25.0, 10.0)
	for q in def.pieces("gallery"):
		gallery(q, Color(0.66, 0.55, 0.47), Color(1.0, 0.85, 0.75), Color(1.0, 0.7, 0.4))
	_temple()
	_village()
	_bamboo(def.piece("bamboo"))
	_blossom()
	grass(0.42, 1.0, Color(1.0, 1.0, 0.72), func(p: Vector3) -> bool: return p.y > LAKE_Y + 0.8 and not _in_building(p))
	_stage()
	_peaks()
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.68, 0.8, 0.95))
	g.set_color(1, Color(1.0, 0.86, 0.9, 0.95))
	drifting(170, Vector2(0.13, 0.09), g, Vector3(2.2, -0.9, 1.2), 260.0, 5.0)

func built_on(p: Vector3, r: float) -> bool:
	return _taken.any(func(q: Vector3) -> bool: return Vector2(q.x - p.x, q.y - p.z).length() < q.z + r)

func _claim(p: Vector3, r: float) -> bool:
	for q in _taken:
		if Vector2(q.x - p.x, q.y - p.z).length() < q.z + r:
			return false
	_taken.append(Vector3(p.x, p.z, r))
	return true

func _lake() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(3400, 1100)
	plane.subdivide_width = 6
	plane.subdivide_depth = 4
	var water := shader("water", {"noise_tex": SurfaceValues.NOISE, "deep": Color(0.02, 0.06, 0.09), "shallow": Color(0.1, 0.17, 0.2),
		"ripple": 0.3, "scale": 0.03}.merged(water_light(Color(1.0, 0.66, 0.5), 4.0)))
	var lake := add_mesh(plane, water, "Lake")
	lake.position = from_plan(0.0, 940.0, LAKE_Y)
	lake.set_meta(FlatMirror.FLAT, lake.position.y)
	# A great gate standing in the water, and boats by it.
	var gate := add_mesh(_gate_mesh(9.0, 16.0, 1.15), null, "LakeGate", 0.0, true)
	gate.position = from_plan(130.0, 540.0, LAKE_Y - 1.0)
	gate.rotation.y = 0.12
	var hull := RedlineKit.build([[RedlineKit.box(Vector3(1.8, 0.7, 7.0)), RedlineKit.at(0, 0.25, 0), TIMBER], [RedlineKit.box(Vector3(1.5, 0.15, 7.6)), RedlineKit.at(0, 0.65, 0), TIMBER.lightened(0.15)],
		[RedlineKit.box(Vector3(1.9, 1.5, 2.6)), RedlineKit.at(0, 1.3, 0.4), CREAM], [_roof(2.8, 3.8, 0.7, 0.5), RedlineKit.at(0, 2.1, 0.4), SLATE], [ThemeKit.sphere(0.24, -1.0, 8), RedlineKit.at(0, 1.6, -2.0), Color(1.0, 0.45, 0.16, 0.5), 3.0]])
	var boats: Array[Transform3D] = []
	for e: Array in [[60, 520, 0.3], [205, 575, 1.4], [-150, 530, 2.2], [-250, 600, 0.9], [330, 560, 2.7]]:
		boats.append(Transform3D(Basis(Vector3.UP, e[2]), from_plan(e[0], e[1], LAKE_Y)))
	scatter("Boats", hull, boats, 700.0)

# ------------------------------------------------------------------ timber and tiles

## A tiled roof with a hanging curve and corners that lift; `ridge` (0-1) is the flat ridge's share of w.
static func _roof(w: float, d: float, rise: float, ridge: float = 0.0, lift: float = 0.35) -> Array:
	const N := 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var at := func(a: int, b: int) -> Vector3:
		var u := a / float(N) * 2.0 - 1.0
		var v := b / float(N) * 2.0 - 1.0
		var r := maxf(maxf(0.0, absf(u) - ridge) / maxf(0.01, 1.0 - ridge), absf(v))
		return Vector3(u * w * 0.5, rise * pow(1.0 - r, 1.45) + rise * lift * pow(absf(u * v), 5.0), v * d * 0.5)
	for a in N:
		for b in N:
			var p00: Vector3 = at.call(a, b)
			var p10: Vector3 = at.call(a + 1, b)
			var p01: Vector3 = at.call(a, b + 1)
			var p11: Vector3 = at.call(a + 1, b + 1)
			var turn := (a < N / 2) == (b < N / 2)  # the folds run to the corners
			for q: Vector3 in ([p00, p10, p11, p00, p11, p01] if turn else [p00, p10, p01, p10, p11, p01]):
				st.add_vertex(q)
	st.generate_normals()
	st.index()
	return st.commit_to_arrays()

static func _gate_mesh(half: float, high: float, thick: float) -> ArrayMesh:
	var parts: Array = []
	for x: float in [-1.0, 1.0]:
		parts.append([RedlineKit.tube(0.52 * thick, 0.44 * thick, high + 1.2, 10), RedlineKit.at(x * half, (high + 1.2) * 0.5 - 0.6, 0, Basis(Vector3.BACK, x * 0.02)), RED])
		parts.append([RedlineKit.tube(0.62 * thick, 0.6 * thick, 1.5, 10), RedlineKit.at(x * half, 0.3, 0), BLACK])
		parts.append([RedlineKit.box(Vector3(half * 1.24, 0.5 * thick, 0.95 * thick)), RedlineKit.at(x * half * 0.6, high + 1.16 * thick, 0, Basis(Vector3.BACK, x * 0.035)), BLACK])
		parts.append([RedlineKit.box(Vector3(half * 1.18, 0.55 * thick, 0.7 * thick)), RedlineKit.at(x * half * 0.57, high + 0.62 * thick, 0, Basis(Vector3.BACK, x * 0.03)), RED])
	parts.append([RedlineKit.box(Vector3(half * 2.24, 0.62 * thick, 0.46 * thick)), RedlineKit.at(0, high - 1.4 * thick, 0), RED])
	parts.append([RedlineKit.box(Vector3(0.9 * thick, 1.5 * thick, 0.3 * thick)), RedlineKit.at(0, high - 0.35 * thick, 0), Color(0.75, 0.52, 0.14, 0.4), 0.0, 0.6])
	return RedlineKit.build(parts)

## Gate after gate over the road, so close they flicker past.
func _gates(q: Dictionary) -> void:
	var sp := span(q)
	var half := 0.0
	for i in range(sp.x, sp.y):
		half = maxf(half, t.wall_line(posmod(i, path.count())) + 0.8)
	var xf: Array[Transform3D] = []
	var lamps: Array[Transform3D] = []
	var s := float(q["from"])
	var to := s + fposmod(float(q["to"]) - s, path.length)
	var k := 0
	while s <= to:
		var i := path.index_at(s)
		xf.append(Transform3D(facing(i), path.positions[i] - Vector3.UP * 0.3))
		light.shade(s - 0.7, s + 0.7, 0.55, 1.4)
		if k % 2 == 0:
			for side: float in [-1.0, 1.0]:
				lamps.append(Transform3D(facing(i), path.positions[i] + path.right_at(i) * side * (half - 1.5) + Vector3.UP * (GATE_HIGH - 1.4)))
				light.pool(s, 0.5 + 0.42 * side, 4.5, 0.4, look.lamp_color * 0.8)
			light.pool(s, 0.5, 8.0, 1.4, Color(1.0, 0.24, 0.12) * 0.12)
			for side: float in [-1.0, 1.0]:
				light.mirror(side, s - 0.6, s + 0.6, 0.0, 8.0, Color(0.8, 0.12, 0.05) * 0.8)
		s += GATE_EVERY
		k += 1
	scatter("Gates", _gate_mesh(half, GATE_HIGH + 1.4, 1.0), xf, 640.0, [], [], false, true, 160.0)
	scatter("GateLanterns", _lantern_mesh(), lamps, 300.0)

## A paper lantern on its cord.
static func _lantern_mesh() -> ArrayMesh:
	return RedlineKit.build([[ThemeKit.sphere(0.42, 1.05, 8), Transform3D(), Color(1.0, 0.42, 0.16, 0.6), 2.4], [RedlineKit.tube(0.2, 0.2, 0.14, 8), RedlineKit.at(0, 0.52, 0), BLACK], [RedlineKit.tube(0.2, 0.2, 0.14, 8), RedlineKit.at(0, -0.52, 0), BLACK],
		[RedlineKit.box(Vector3(0.03, 0.7, 0.03)), RedlineKit.at(0, 0.9, 0), BLACK]])

static func _pagoda() -> ArrayMesh:
	var parts: Array = [[RedlineKit.box(Vector3(15, 3.0, 15)), RedlineKit.at(0, 0.0, 0), STONE]]
	var y := 1.5
	for k in 5:
		var w := 9.0 - k * 0.9
		parts.append([RedlineKit.box(Vector3(w, 4.4, w)), RedlineKit.at(0, y + 2.2, 0), CREAM])
		for x: float in [-0.5, -0.17, 0.17, 0.5]:
			parts.append([RedlineKit.box(Vector3(0.36, 4.4, w + 0.3)), RedlineKit.at(x * w, y + 2.2, 0), RED])
			parts.append([RedlineKit.box(Vector3(w + 0.3, 4.4, 0.36)), RedlineKit.at(0, y + 2.2, x * w), RED])
		parts.append([RedlineKit.box(Vector3(w + 1.9, 0.3, w + 1.9)), RedlineKit.at(0, y + 0.2, 0), RED])
		parts.append([RedlineKit.box(Vector3(w + 3.6, 0.5, w + 3.6)), RedlineKit.at(0, y + 4.3, 0), TIMBER])
		parts.append([_roof(w + 7.0, w + 7.0, 2.6), RedlineKit.at(0, y + 4.5, 0), SLATE, 0.0, 0.2])
		y += 6.1
	parts.append([RedlineKit.tube(0.22, 0.1, 8.5, 6), RedlineKit.at(0, y + 4.0, 0), Color(0.7, 0.48, 0.14, 0.35), 0.0, 0.8])
	for k in 6:
		parts.append([RedlineKit.tube(0.85 - k * 0.09, 0.85 - k * 0.09, 0.16, 8), RedlineKit.at(0, y + 2.6 + k * 0.75, 0), Color(0.7, 0.48, 0.14, 0.35), 0.0, 0.8])
	return RedlineKit.build(parts)

static func _hall(w: float, d: float, h: float, wall: Color, post: Color, double: bool, lit: float) -> ArrayMesh:
	var parts: Array = [[RedlineKit.box(Vector3(w + 3.0, 3.4, d + 3.0)), RedlineKit.at(0, -0.7, 0), STONE], [RedlineKit.box(Vector3(w, h, d)), RedlineKit.at(0, 1.0 + h * 0.5, 0), wall]]
	var n := maxi(3, int(w / 3.4))
	for k in n + 1:
		var x := (float(k) / n - 0.5) * (w + 0.5)
		for z: float in [-1.0, 1.0]:
			parts.append([RedlineKit.box(Vector3(0.42, h, 0.42)), RedlineKit.at(x, 1.0 + h * 0.5, z * (d * 0.5 + 0.2)), post])
	for k in n:  # paper screens with a lamp behind
		var x := ((k + 0.5) / n - 0.5) * (w + 0.5)
		for z: float in [-1.0, 1.0]:
			parts.append([RedlineKit.box(Vector3(w / n * 0.62, h * 0.55, 0.1)), RedlineKit.at(x, 1.0 + h * 0.42, z * (d * 0.5 + 0.06)), Color(1.0, 0.72, 0.4, 0.8), lit])
	parts.append([_roof(w + 6.0, d + 6.0, d * 0.42, 0.5), RedlineKit.at(0, 1.0 + h, 0), SLATE, 0.0, 0.2])
	parts.append([RedlineKit.box(Vector3(w + 3.4, 0.4, d + 3.4)), RedlineKit.at(0, 0.95 + h, 0), TIMBER])
	parts.append([RedlineKit.box(Vector3((w + 6.0) * 0.52, 0.55, 0.6)), RedlineKit.at(0, 1.15 + h + d * 0.42, 0), SLATE.lightened(0.05)])
	if double:
		var y := 1.0 + h + d * 0.2
		parts.append([RedlineKit.box(Vector3(w * 0.62, h * 0.9, d * 0.56)), RedlineKit.at(0, y + h * 0.45, 0), wall])
		for k in n + 1:
			parts.append([RedlineKit.box(Vector3(0.36, h * 0.9, d * 0.6)), RedlineKit.at((float(k) / n - 0.5) * w * 0.64, y + h * 0.45, 0), post])
		parts.append([_roof(w * 0.62 + 7.0, d * 0.56 + 7.0, d * 0.4, 0.5), RedlineKit.at(0, y + h * 0.9, 0), SLATE, 0.0, 0.2])
	return RedlineKit.build(parts)

## Halls, pagodas and stone lanterns along the start.
func _temple() -> void:
	var sites: Array = [["Pagoda", _pagoda(), [[-40.0, -1.0, 44.0], [300.0, -1.0, 62.0], [1050.0, 1.0, 58.0], [2700.0, 1.0, 60.0]], 9.0],
		["GreatHall", _hall(26.0, 15.0, 6.5, CREAM, RED, true, 0.5), [[95.0, -1.0, 36.0], [-190.0, -1.0, 40.0]], 18.0],
		["Hall", _hall(15.0, 10.0, 4.4, CREAM, RED, false, 0.6), [[30.0, -1.0, 27.0], [165.0, -1.0, 24.0], [225.0, -1.0, 25.0], [-110.0, -1.0, 25.0], [-260.0, -1.0, 27.0], [-320.0, 1.0, 26.0], [250.0, 1.0, 24.0]], 10.0]]
	for e: Array in sites:
		var xf: Array[Transform3D] = []
		for p: Array in e[2]:
			var i := path.index_at(p[0])
			var at := edge(i, p[1], p[2])
			if gap(at, 60.0) < float(e[3]) + 3.0 or not _claim(at, float(e[3]) + 2.0):
				continue
			var low := INF
			for c: Vector2 in [Vector2(-8, -8), Vector2(8, -8), Vector2(8, 8), Vector2(-8, 8)]:
				low = minf(low, ground.at(at.x + c.x, at.z + c.y))
			at.y = low + 0.8
			xf.append(Transform3D(facing(i) * Basis(Vector3.UP, PI * 0.5), at))
			cast_shade(at, 22.0, 6.0)
		scatter(e[0], e[1], xf, 0.0, [], [], false, true)
	var toro := RedlineKit.build([[RedlineKit.tube(0.5, 0.42, 0.4, 6), RedlineKit.at(0, 0.2, 0), STONE], [RedlineKit.tube(0.18, 0.16, 1.3, 6), RedlineKit.at(0, 1.0, 0), STONE], [RedlineKit.box(Vector3(0.62, 0.5, 0.62)), RedlineKit.at(0, 1.9, 0), Color(1.0, 0.6, 0.28, 0.6), 2.2],
		[RedlineKit.tube(0.4, 0.44, 0.16, 6), RedlineKit.at(0, 1.62, 0), STONE], [RedlineKit.tube(0.72, 0.1, 0.5, 6), RedlineKit.at(0, 2.38, 0), STONE]])
	var xf2: Array[Transform3D] = []
	var hang: Array[Transform3D] = []
	var cords: Array = []
	var from := float(def.piece("temple")["from"])
	var len := fposmod(float(def.piece("temple")["to"]) - from, path.length)
	var s := 0.0
	while s < len:
		var i := path.index_at(from + s)
		var stand := path.dists[i] < 110.0 or path.dists[i] > path.length - 110.0
		for side: float in [-1.0, 1.0]:
			if side > 0.0 and stand:
				continue
			var p := edge(i, side, 1.7)
			p.y = maxf(ground.at(p.x, p.z), path.positions[i].y - 0.6)
			xf2.append(Transform3D(facing(i), p))
			light.pool(from + s, 0.5 + 0.48 * side, 5.0, 0.3, look.lamp_color * 0.5)
		s += 13.0
	# Strings of paper lanterns right across the road.
	for d: float in [-150.0, -60.0, 130.0, 190.0, 250.0, 310.0]:
		var i := path.index_at(d)
		var w := t.wall_line(i) + 1.6
		var last := Vector3.INF
		for k in 13:
			var u := k / 12.0 * 2.0 - 1.0
			var p := path.positions[i] + path.right_at(i) * u * w + Vector3.UP * (10.4 - 2.2 * (1.0 - u * u))
			if k > 0 and k < 12:
				hang.append(Transform3D(facing(i), p - Vector3.UP * 0.8))
			if last != Vector3.INF:
				cords.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(last, p, 0.06), BLACK])
			last = p
		for side: float in [-1.0, 1.0]:
			cords.append([RedlineKit.tube(0.16, 0.12, 12.5, 6), RedlineKit.at(0, 0, 0).translated(edge(i, side, 1.0, 4.4)), RED])
		light.pool(d, 0.5, 9.0, 1.2, look.lamp_color * 0.5)
	scatter("StoneLanterns", toro, xf2, 260.0, [], [], true, true)
	scatter("PaperLanterns", _lantern_mesh(), hang, 420.0)
	add_mesh(RedlineKit.build(cords), null, "LanternCords", 520.0)

## Farmhouses under dark roofs, on the slopes and by the water.
func _village() -> void:
	var a: Array[Transform3D] = []
	var b: Array[Transform3D] = []
	for k in 900:
		if a.size() + b.size() >= 74:
			break
		var p: Vector3
		if k % 3 == 0:
			p = edge(rng.randi() % path.count(), 1.0 if rng.randf() < 0.5 else -1.0, rng.randf_range(16.0, 60.0))
		else:
			p = from_plan(rng.randf_range(-620, 640), rng.randf_range(-120, 430))
		if gap(p, 40.0) < 12.0 or ground.at(p.x, p.z) < LAKE_Y + 2.0 or ground.normal(p.x, p.z).y < 0.93 or not _claim(p, 9.0):
			continue
		p.y = ground.at(p.x, p.z) - 0.9
		(a if k % 2 == 0 else b).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p))
	scatter("FarmA", _hall(11.0, 7.5, 3.2, CREAM, TIMBER, false, 0.9), a, 760.0, [], [], false, true, 420.0)
	scatter("FarmB", _hall(8.0, 6.0, 5.4, Color(0.4, 0.28, 0.2, 0.9), TIMBER, false, 0.9), b, 760.0, [], [], false, true, 420.0)

# ------------------------------------------------------------------ what grows here

## Tall green stems crowding the road, their tops leaning in over it.
func _bamboo(q: Dictionary) -> void:
	var mat := shader("bamboo", {"leaves": load(BAMBOO)})
	var kinds: Array[ArrayMesh] = [_bamboo_stem(0, mat), _bamboo_stem(1, mat)]
	var sp := span(q)
	var xf: Array = [[] as Array[Transform3D], [] as Array[Transform3D]]
	for k in 1500:
		var i := posmod(rng.randi_range(sp.x, sp.y), path.count())
		var side := 1.0 if k % 2 == 0 else -1.0
		var p := edge(i, side, 1.2 + pow(rng.randf(), 1.7) * 26.0)
		if gap(p, 30.0) < 1.0:
			continue
		p.y = ground.at(p.x, p.z) - 0.4
		# leaning over the road
		var inward := -path.right_at(i) * side
		var yaw := atan2(-inward.z, inward.x) + rng.randf_range(-0.7, 0.7)
		xf[k / 2 % 2].append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.72, 1.15)), p))
	for k in 2:
		scatter("Bamboo%d" % k, kinds[k], xf[k], 230.0, [], [], true, true, 90.0)
	var from := float(q["from"])
	var to := from + fposmod(float(q["to"]) - from, path.length)
	light.shade(from + 8.0, to - 8.0, 0.5, 18.0)
	var s := from + 12.0
	while s < to - 10.0:  # flecks of sun that get through
		light.pool(s, rng.randf(), rng.randf_range(1.2, 3.6), rng.randf_range(0.08, 0.3), sunlight(Color(1.0, 0.86, 0.58) * rng.randf_range(0.5, 1.4)))
		s += rng.randf_range(1.6, 4.4)

## One bent stem and the sprays of leaves on its upper two thirds.
func _bamboo_stem(kind: int, mat: ShaderMaterial) -> ArrayMesh:
	const SIDES := 5
	const RISE := 4.2  # m, one length of stem
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv2(Vector2.ZERO)
	var at: Array[Vector3] = [Vector3.ZERO]
	for k in 4:
		at.append(at[k] + Vector3(k * (0.35 + 0.2 * kind), RISE, 0))
	for k in at.size():
		for j in SIDES + 1:
			var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * j / SIDES)
			st.set_normal(out)
			st.set_uv(Vector2(float(j) / SIDES, at[k].y))
			st.add_vertex(at[k] + out * (0.12 - k * 0.022))
	for k in at.size() - 1:
		for j in SIDES:
			var a := k * (SIDES + 1) + j
			for v: int in [a, a + 1, a + SIDES + 1, a + 1, a + SIDES + 2, a + SIDES + 1]:
				st.add_index(v)
	st.set_uv2(Vector2.RIGHT)
	var r := RandomNumberGenerator.new()
	r.seed = 5 + kind
	var n := at.size() * (SIDES + 1)
	for k in SPRAYS:
		var u := lerpf(0.34, 1.0, (k + r.randf()) / SPRAYS) * (at.size() - 1.001)
		var from := at[int(u)].lerp(at[int(u) + 1], fposmod(u, 1.0))
		var dir := Vector3.RIGHT.rotated(Vector3.UP, k * 2.4 + r.randf_range(-0.4, 0.4))
		var up := Vector3.UP.rotated(dir, r.randf_range(-0.9, 0.9))
		var size := r.randf_range(2.5, 3.7)
		var cell := 0.5 * (k % 2)
		st.set_normal(dir.cross(up).normalized())
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(Vector2(cell + 0.002 + c.x * 0.496, c.y))
			st.add_vertex(from + dir * c.x * size + up * (0.44 - c.y) * size)
		for v: int in [0, 1, 2, 0, 2, 3]:
			st.add_index(n + v)
		n += 4
	var m := st.commit()
	m.surface_set_material(0, mat)
	return m

func _blossom() -> void:
	tree_mat.set_shader_parameter("gain", 1.2)
	tree_mat.set_shader_parameter("glow_through", 0.55)
	# An avenue close to the road...
	var s := 0.0
	while s < path.length:
		var i := path.index_at(s)
		s += rng.randf_range(6.5, 10.0)
		if t.in_piece(i, "bamboo", 10.0) or t.in_piece(i, "viaduct", 12.0) or t.in_piece(i, "gallery", 14.0):
			continue
		for side: float in [-1.0, 1.0]:
			if side > 0.0 and (path.dists[i] < 115.0 or path.dists[i] > path.length - 115.0):
				continue
			if rng.randf() < 0.22:
				continue
			var p := edge(i, side, rng.randf_range(3.6, 7.0))
			if gap(p, 24.0) < 3.0 or _in_building(p):
				continue
			p.y = ground.at(p.x, p.z) - 0.1
			tree("cherry", p, rng.randf_range(0.95, 1.4), PINKS[rng.randi() % 4])
	# ...and groves all over the mountain, pines and cedars between them.
	for k in 5200:
		var p := edge(rng.randi() % path.count(), 1.0 if k % 2 == 0 else -1.0, rng.randf_range(10.0, 75.0)) if k % 5 < 2 else from_plan(rng.randf_range(-760, 780), rng.randf_range(-760, 440))
		var y := ground.at(p.x, p.z)
		if gap(p, 40.0) < 7.0 or y < LAKE_Y + 1.5 or ground.normal(p.x, p.z).y < 0.72 or _in_building(p) or near_piece(p, "viaduct"):
			continue
		p.y = y - 0.2
		var grove := _n.get_noise_2d(p.x * 2.2 + 300.0, p.z * 2.2)
		if grove > -0.06:
			tree("cherry", p, rng.randf_range(0.8, 1.5), PINKS[rng.randi() % 4], false)
		elif k % 3 == 0:
			tree("pine", p, rng.randf_range(0.6, 1.05), Color(0.8, 1.0, 0.72), false)
		else:
			tree("fir_a" if k % 2 == 0 else "cypress_b", p, rng.randf_range(0.7, 1.15), Color(0.72, 0.9, 0.66), false)
	flush_trees(520.0, 2, {"cherry": {"atlas": load("res://assets/textures/redline/cherry.png"), "gain": 0.92, "glow_through": 0.5}})

func near_piece(p: Vector3, kind: String) -> bool:
	var i := near_sample(p)
	return i >= 0 and t.in_piece(i, kind, 8.0)

func _in_building(p: Vector3) -> bool:
	for q in _taken:
		if Vector2(q.x - p.x, q.y - p.z).length() < q.z:
			return true
	return false

func _stage() -> void:
	for s: float in [10.0, 50.0, -75.0]:
		grandstand(s, 1.0)
	flag_rows([[-90.0, 110.0, 10.0], [1250.0, 1400.0, 12.0]], [Color(0.75, 0.07, 0.04), Color(0.93, 0.9, 0.86), Color(0.98, 0.5, 0.66), Color(0.1, 0.12, 0.3)])
	var at := 0
	for e: Array in [[760.0, 2], [1180.0, 7], [1700.0, 1], [2500.0, 5], [2860.0, 3]]:
		board_over(e[0], e[1], at, Color(0.3, 0.06, 0.04, 0.5), RED)
		at += 1

# ------------------------------------------------------------------ the horizon

func _peaks() -> void:
	var far := ground_mat.duplicate() as ShaderMaterial
	storm_mats.append(far)
	far.set_shader_parameter("ground_gain", 0.8)
	mountains(950.0, 2200.0, 0.0, 360.0, -20.0, 260.0, 9, far, 0.6)
	var high := far.duplicate() as ShaderMaterial
	storm_mats.append(high)
	high.set_shader_parameter("snow_line", 430.0)
	high.set_shader_parameter("snow_soft", 90.0)
	mountains(2000.0, 3300.0, -150.0, 60.0, -30.0, 520.0, 23, high, 0.9)
	_cone(from_plan(1050.0, -2350.0, 0.0), 1750.0, 1120.0)
	_balloons([[-240.0, 160.0, 150.0, 0.95], [260.0, 120.0, 175.0, 0.02], [60.0, -240.0, 210.0, 0.9]])

var _volcano: MeshInstance3D
const MOONLIT := Color(0.3, 0.37, 0.55)

## The great snow-capped volcano over it all, painted through the morning air: fog would swallow it.
func _cone(at: Vector3, r: float, high: float) -> void:
	const SEG := 96
	const ROWS := 30
	var air := Color(0.74, 0.62, 0.74) if t.time == RedlineTime.OWN else look.fog_color
	var shine := MOONLIT if look.night else Color.WHITE  # it is painted, not lit
	var rock := Color(0.27, 0.27, 0.37)
	var snow := Color(1.0, 0.93, 0.94)
	var pos := PackedVector3Array()
	for row in ROWS + 1:
		var u := float(row) / ROWS
		var y := high * pow(1.0 - u, 1.9)  # a long hanging slope
		for k in SEG:
			var a := TAU * k / SEG
			var rib := (_n.get_noise_2d(cos(a) * 1500.0, sin(a) * 1500.0) + 0.5 * _n.get_noise_2d(cos(a) * 4200.0, sin(a) * 4200.0)) * 0.2 * smoothstep(0.02, 0.4, u)
			var rr := (74.0 + (r - 74.0) * u) * (1.0 + rib)
			pos.append(Vector3(cos(a) * rr, y + (_n.get_noise_2d(a * 160.0, 7.0) * 34.0 if row == 0 else 0.0) - 60.0, sin(a) * rr))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in ROWS + 1:
		for k in SEG:
			var p := pos[row * SEG + k]
			var along := pos[row * SEG + (k + 1) % SEG] - pos[row * SEG + posmod(k - 1, SEG)]
			var down := pos[mini(row + 1, ROWS) * SEG + k] - pos[maxi(row - 1, 0) * SEG + k]
			var n := down.cross(along).normalized()
			if n.y < 0.0:
				n = -n
			var lit := clampf(n.dot(to_sun) * 1.5 + 0.12, 0.0, 1.0)
			var line := 560.0 + 170.0 * _n.get_noise_2d(k * 23.0, 3.0) + 90.0 * _n.get_noise_2d(k * 61.0, p.y * 0.2)
			var c := rock.lerp(snow, smoothstep(line - 45.0, line + 45.0, p.y))
			c = Color(c.r * lerpf(0.5, 1.1, lit), c.g * lerpf(0.54, 0.98, lit), c.b * lerpf(0.72, 0.92, lit))
			st.set_color((c * shine).lerp(air, lerpf(0.9, 0.28, smoothstep(0.0, 620.0, p.y))))
			st.add_vertex(p)
	for row in ROWS:
		for k in SEG:
			var a := row * SEG + k
			var b := row * SEG + (k + 1) % SEG
			for e: int in [a, b, a + SEG, b, b + SEG, a + SEG]:
				st.add_index(e)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.disable_fog = true
	_volcano = add_mesh(st.commit(), mat, "Volcano")
	_volcano.position = at

func on_storm(on: bool) -> void:
	super(on)
	if _volcano != null:
		_volcano.visible = not on

func water_at(_x: float, _z: float) -> float:
	return LAKE_Y
