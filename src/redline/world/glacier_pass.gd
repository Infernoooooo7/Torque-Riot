extends RedlineOpenWorld
## Glacier Pass: an alpine day. Flat out over a dam between a lake and a gorge, up two hairpins through
## the firs, avalanche galleries and an arch bridge at the top, then fast sweepers home.

const LAKE_Y := 11.0
const HALF := Vector2(1560, 1420)
const SNOW_LINE := 47.0

var _noise2 := FastNoiseLite.new()

func barrier(i: int, side: float) -> StringName:
	if t.in_piece(i, "gallery"):
		return &"none"
	if t.in_piece(i, "dam"):
		return &"concrete" if side > 0.0 else &"railing"
	if t.in_piece(i, "bridge_arch"):
		return &"railing"
	return &"rail"

func chevron_color() -> Color:
	return Color(1.0, 0.12, 0.08, 0.4)

func probe_spots() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for q in def.pieces("gallery"):
		out.append(float(q["from"]) + 70.0)
	return out

## Heights without the road: a lake basin inside the loop, a gorge below the dam, slopes that climb
## north to the pass and walls of rock all round.
func shape(wx: float, wz: float) -> float:
	var x := wx + def.plan_origin.x
	var z := wz + def.plan_origin.y
	var n := _noise2.get_noise_2d(x, z)
	var h := lerpf(26.0, 84.0, smoothstep(220.0, -300.0, z)) + n * 16.0
	var lake := Vector2((x + 20.0) / 300.0, (z - 215.0) / 128.0).length()
	h = lerpf(LAKE_Y - 14.0, h, smoothstep(0.86, 1.25, lake + n * 0.12))
	# the gorge south of the dam, narrow at the wall, opening towards the plain
	var south := z - 372.0
	if south > -30.0:
		var wide := 125.0 + south * 0.25
		var cut := smoothstep(wide + 95.0, wide - 20.0, absf(x + 20.0 + south * 0.12) + n * 45.0) * smoothstep(-12.0, 26.0, south)
		h = lerpf(h, -78.0 + n * 14.0, cut)
	# a ravine under the arch bridge at the top
	var r := Vector2(x - 105.0, z + 320.0)
	var along := absf(r.x * 0.86 + r.y * 0.5)
	h -= 58.0 * smoothstep(48.0, 10.0, along) * smoothstep(-190.0, -130.0, r.y) * smoothstep(210.0, 110.0, absf(r.y))
	var out := maxf(absf(x) - 560.0, absf(z + 20.0) - 480.0)
	h += maxf(0.0, out) * 0.75 * (0.8 + n) * (0.0 if south > 0.0 and absf(x) < 330.0 else 1.0)
	return h

func rule(i: int) -> Dictionary:
	if t.in_piece(i, "dam", 6.0):
		return {"clear": 11.0, "up": 0.2}
	if t.in_piece(i, "bridge_arch"):
		return {"clear": 16.0, "up": 1.2}
	if t.in_piece(i, "gallery", 4.0):
		return {"open": -1.0, "roof": TUBE + 4.0, "up": 1.3}
	return {"up": 0.85, "down": 0.8}

func dress() -> void:
	_noise2.seed = 77
	_noise2.frequency = 0.0055
	_noise2.fractal_octaves = 5
	ground_mat = shader("terrain", {"ground_tex": load("res://assets/textures/aerial_grass_rock/aerial_grass_rock_1k_albedo.jpg"),
		"rock_tex": load("res://assets/textures/dark_rock_02/dark_rock_02_1k_albedo.jpg"), "rock_normal": load("res://assets/textures/dark_rock_02/dark_rock_02_1k_normal.jpg"),
		"noise_tex": RedlineWorld.noise_texture(), "ground_a": Color(0.66, 0.8, 0.45), "ground_b": Color(0.42, 0.58, 0.34), "ground_gain": 1.5,
		"rock_tint": Color(0.86, 0.92, 1.0), "rock_gain": 1.9, "snow_line": SNOW_LINE, "snow_soft": 22.0, "bands": 0.4})
	open_country(HALF, 7.8, shape, rule)
	ground.build(self, ground_mat, -200.0, 0.0)
	verges(func(i: int, side: float) -> float:
		if t.in_piece(i, "dam", 4.0) or t.in_piece(i, "bridge_arch"):
			return 0.0
		if t.in_piece(i, "gallery", 3.0):
			return 0.0 if side > 0.0 else 9.0
		return 13.0)
	_water()
	_dam()
	for q in def.pieces("gallery"):
		gallery(q, Color(0.6, 0.62, 0.65), Color(0.95, 0.97, 1.0), Color(1.0, 0.85, 0.6))
	viaduct(def.piece("bridge_arch"), Color(0.6, 0.62, 0.64, 1.0), 26.0, 11.0)
	_forest()
	_markers()
	_life()
	_peaks()

func _water() -> void:
	var sp := span(def.piece("dam"))
	var st := SurfaceTool.new()  # from the dam's foot to the far shore
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := Vector3.INF
	for i in range(sp.x - 16, sp.y + 17, 4):
		var p := edge(i, 1.0, 1.2)
		p.y = LAKE_Y
		if last != Vector3.INF:
			var north := Vector3(0, 0, -300)
			for q: Vector3 in [last, p, p + north, last, p + north, last + north]:
				st.set_normal(Vector3.UP)
				st.add_vertex(q)
		last = p
	var water := shader("water", {"noise_tex": RedlineWorld.noise_texture(), "deep": Color(0.0, 0.1, 0.13), "shallow": Color(0.02, 0.32, 0.34),
		"ripple": 0.22, "scale": 0.03, "sun_dir": to_sun, "sun_color": Color(1.0, 0.95, 0.85), "glitter": 2.5})
	add_mesh(st.commit(), water, "Lake")
	var river := PlaneMesh.new()
	river.size = Vector2(260, 620)
	add_mesh(river, water, "River").position = from_plan(-50.0, 700.0, -76.0)

## The dam: a curved concrete face falling into the gorge, buttresses, spillways and a walkway.
func _dam() -> void:
	var sp := span(def.piece("dam"))
	var con := Color(0.66, 0.67, 0.68, 1.0)
	var dark := Color(0.45, 0.46, 0.48, 1.0)
	var a := sp.x
	while a < sp.y:
		var b := mini(a + CHUNK, sp.y)
		var s := RedlineStrip.new()
		s.sweep(path, a, b, 4, -1.0, t.wall_line, [[0.3, 0.1, con, 0.0], [2.2, 0.1, con, 0.0], [2.2, -1.4, con, 0.0], [1.0, -1.8, dark, 0.0], [1.6, -16.0, con, 0.0], [5.0, -45.0, con, 0.0], [14.0, -100.0, dark, 0.0]], false)
		s.sweep(path, a, b, 4, 1.0, t.wall_line, [[0.5, 0.2, con, 0.0], [1.9, 0.2, con, 0.0], [1.9, -1.2, con, 0.0], [1.0, -1.5, dark, 0.0], [1.4, -14.0, dark, 0.0]], false)
		add_mesh(s.commit(), strip_mat, "Dam%d" % a, 0.0)
		a = b
	var fins: Array[Transform3D] = []
	var gates: Array[Transform3D] = []
	var k := 0
	for i in range(sp.x + 6, sp.y - 4, 9):
		fins.append(Transform3D(facing(i), edge(i, -1.0, 0.0)))
		if k % 4 == 1:
			gates.append(Transform3D(facing(i + 4), edge(i + 4, -1.0, 0.0)))
		k += 1
	var fin := RedlineKit.build([[RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(-1.2, -2.0, 0), Vector3(-14.0, -100.0, 0), 2.6), Color(0.56, 0.57, 0.59, 0.9)]])
	scatter("DamFins", fin, fins, 0.0)
	# Water falling from the open gates.
	var falls := RedlineKit.build([[RedlineKit.box(Vector3(2.4, 3.0, 9.0)), RedlineKit.at(-1.6, -9.5, 0), Color(0.2, 0.21, 0.23, 0.8)],
		[RedlineKit.box(Vector3.ONE), Transform3D(RedlineKit.beam(Vector3(-3.0, -11.0, 0), Vector3(-15.5, -92.0, 0), 1.0).basis * Basis.from_scale(Vector3(6.5, 1.6, 1)), Vector3(-9.2, -51.5, 0)), Color(0.88, 0.94, 0.98, 0.7), 0.12]])
	scatter("Spillways", falls, gates, 0.0)
	# Control towers on the crest.
	for u: float in [0.2, 0.8]:
		var i := posmod(lerpf(sp.x, sp.y, u) as int, path.count())
		var parts: Array = [[RedlineKit.box(Vector3(9, 26, 9)), RedlineKit.at(0, -3.0, 0), Color(0.62, 0.63, 0.65, 0.9)], [RedlineKit.box(Vector3(11, 3.4, 11)), RedlineKit.at(0, 11.4, 0), Color(0.1, 0.14, 0.19, 0.12), 0.0, 0.6],
			[RedlineKit.box(Vector3(12, 0.7, 12)), RedlineKit.at(0, 13.4, 0), Color(0.75, 0.76, 0.78, 0.8)], [RedlineKit.box(Vector3(12, 0.7, 12)), RedlineKit.at(0, 9.4, 0), Color(0.75, 0.76, 0.78, 0.8)],
			[RedlineKit.tube(0.15, 0.05, 9.0, 5), RedlineKit.at(3, 18, 3), Color(0.7, 0.1, 0.08, 0.5)]]
		add_mesh(RedlineKit.build(parts), null, "DamTower%d" % i, 0.0, true).transform = Transform3D(facing(i), edge(i, 1.0, 7.5))

func _forest() -> void:
	tree_mat.set_shader_parameter("gain", 1.35)
	tree_mat.set_shader_parameter("glow_through", 0.2)
	tree_mat.set_shader_parameter("snow", 0.5)
	# Walls of firs right behind the rail, then the woods.
	for i in range(0, path.count(), 3):
		if t.in_piece(i, "dam", 10.0) or t.in_piece(i, "gallery", 10.0) or t.in_piece(i, "bridge_arch", 8.0):
			continue
		for side: float in [-1.0, 1.0]:
			for row in 4:
				if rng.randf() < 0.42 + 0.3 * smoothstep(60.0, 90.0, path.positions[i].y):
					continue
				var p := edge(i, side, 4.0 + row * 8.0 + rng.randf_range(-1.2, 6.0))
				if gap(p, 40.0) < 3.0:
					continue
				p.y = minf(ground.at(p.x, p.z), ground.at(p.x + 2.0, p.z)) - 0.3 if row > 1 else lerpf(path.positions[i].y - 0.8, ground.at(p.x, p.z), 0.35 + 0.65 * minf(1.0, row * 0.6)) - 0.4
				tree("fir_a" if rng.randf() < 0.55 else "fir_b", p, rng.randf_range(0.75, 1.35), Color(0.82, 0.95, 0.85), row < 2)
	for k in 5200:
		var x := rng.randf_range(-700, 700)
		var z := rng.randf_range(-620, 560)
		var p := from_plan(x, z)
		var h := ground.at(p.x, p.z)
		if h < LAKE_Y + 2.0 or h > 165.0 or _noise2.get_noise_2d(x * 1.7 - 300.0, z * 1.7) < -0.12 + smoothstep(90.0, 165.0, h) * 0.5 or ground.normal(p.x, p.z).y < 0.7 or gap(p, 40.0) < 24.0:
			continue
		p.y = h - 0.3
		tree("fir_a" if rng.randf() < 0.6 else "fir_b", p, rng.randf_range(0.8, 1.5), Color(0.75, 0.9, 0.85), false)
	flush_trees(620.0, 2)

## Snow stakes in two colours, close and quick; stands and flags on the crest.
func _markers() -> void:
	var stake := RedlineKit.build([[RedlineKit.tube(0.07, 0.06, 2.9, 6), RedlineKit.at(0, 1.45, 0), Color(0.9, 0.25, 0.02, 0.6)], [RedlineKit.tube(0.075, 0.065, 0.5, 6), RedlineKit.at(0, 2.2, 0), Color(0.05, 0.05, 0.05, 0.6)],
		[RedlineKit.box(Vector3(0.16, 0.3, 0.05)), RedlineKit.at(0, 1.6, 0.06), Color(1.0, 0.85, 0.6, 0.3), 1.2]])
	var xf: Array[Transform3D] = []
	for i in range(0, path.count(), 6):
		if t.in_piece(i, "gallery") or t.in_piece(i, "dam"):
			continue
		for side: float in [-1.0, 1.0]:
			xf.append(Transform3D(facing(i), edge(i, side, 0.7, -0.1)))
	scatter("Stakes", stake, xf, 300.0)
	for s: float in [10.0, 50.0, -75.0]:
		grandstand(s, 1.0, 2.6, 16.0)
	var cloth := QuadMesh.new()
	cloth.size = Vector2(1.5, 3.6)
	cloth.subdivide_width = 4
	cloth.subdivide_depth = 2
	cloth.material = shader("flag", {})
	var pole := RedlineKit.build([[RedlineKit.tube(0.07, 0.05, 7.5, 6), RedlineKit.at(0, 3.75, 0), Color(0.75, 0.75, 0.78, 0.4), 0.0, 0.6]])
	var poles: Array[Transform3D] = []
	var flags: Array[Transform3D] = []
	var cols := PackedColorArray()
	var hues: Array[Color] = [Color(0.75, 0.04, 0.05), Color(0.9, 0.9, 0.92), Color(0.02, 0.3, 0.55)]
	var sp := span(def.piece("dam"))
	var k := 0
	for i in range(sp.x + 4, sp.y - 2, 7):
		var p := edge(i, -1.0, 1.2)
		poles.append(Transform3D(facing(i), p))
		flags.append(Transform3D(facing(i) * Basis(Vector3.UP, 0.25), p + Vector3.UP * 5.6 + facing(i) * Vector3(0.8, 0, 0)))
		cols.append(hues[k % 3])
		k += 1
	scatter("FlagPoles", pole, poles, 420.0)
	scatter("Flags", cloth, flags, 420.0, cols)
	var at := 0
	for e: Array in [[330.0, 7], [780.0, 4], [1640.0, 0], [2230.0, 6]]:
		_board(e[0], e[1], at)
		at += 1

func _board(s: float, cell: int, k: int) -> void:
	var i := path.index_at(s)
	if t.covered_at(i):
		return
	var w := t.wall_line(i) + 1.0
	var fr := Color(0.2, 0.21, 0.23, 0.5)
	var parts: Array = [[RedlineKit.box(Vector3(w * 2.0, 0.4, 0.5)), RedlineKit.at(0, 7.4, 0), fr, 0.0, 0.5], [RedlineKit.box(Vector3(w * 2.0, 0.5, 0.9)), RedlineKit.at(0, 11.4, 0), Color(0.86, 0.9, 0.97, 0.8)]]
	for side: float in [-1.0, 1.0]:
		parts.append([RedlineKit.box(Vector3(0.6, 14.0, 0.7)), RedlineKit.at(side * w, 4.6, 0), fr, 0.0, 0.5])
	add_mesh(RedlineKit.build(parts), null, "BoardFrame%d" % k, 520.0, true).transform = Transform3D(facing(i), path.positions[i])
	var b := QuadMesh.new()
	b.size = Vector2(w * 0.96, 3.6)
	for x: float in [-0.5, 0.5]:
		var c := (cell + int(x > 0.0) * 5) % 8
		var m := add_mesh(b, shader("board", {"atlas": load("res://assets/textures/redline/signs.jpg"), "cell": Vector4((c % 2) * 0.25, (c / 2) * 0.25, 0.25, 0.25)}), "Board%d_%d" % [k, int(x + 1.0)], 520.0)
		m.transform = Transform3D(facing(i), path.positions[i] + facing(i) * Vector3(x * w * 0.98, 9.3, 0.3))

## Chalets with their lamps lit, and a cable car over the pass.
func _life() -> void:
	var xf: Array[Transform3D] = []
	var col := PackedColorArray()
	var dat := PackedColorArray()
	var roofs: Array[Transform3D] = []
	var taken: Array[Vector3] = []
	for k in 900:
		if xf.size() >= 46:
			break
		var i := rng.randi() % path.count()
		if t.in_piece(i, "dam", 20.0) or t.in_piece(i, "gallery", 20.0) or t.in_piece(i, "bridge_arch", 20.0):
			continue
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var p := edge(i, side, rng.randf_range(12.0, 46.0))
		var g := ground.at(p.x, p.z)
		if gap(p, 60.0) < 9.0 or ground.normal(p.x, p.z).y < 0.86 or g < LAKE_Y + 3.0 or taken.any(func(q: Vector3) -> bool: return q.distance_to(p) < 17.0):
			continue
		taken.append(p)
		var w := rng.randf_range(9.0, 14.0)
		var d := rng.randf_range(8.0, 11.0)
		var h := rng.randf_range(5.6, 8.6)
		var b := facing(i) * Basis(Vector3.UP, rng.randf_range(-0.4, 0.4) + (PI * 0.5 if k % 2 == 0 else 0.0))
		xf.append(Transform3D(b * Basis.from_scale(Vector3(w, h + 2.0, d)), Vector3(p.x, g - 2.0, p.z)))
		col.append(Color(0.34, 0.19, 0.1).lerp(Color(0.5, 0.33, 0.2), rng.randf()))
		dat.append(Color(rng.randf(), rng.randf(), 0.75, 0))
		roofs.append(Transform3D(b * Basis.from_scale(Vector3(w + 2.6, 3.4, d + 3.0)), Vector3(p.x, g + h - 0.15, p.z)))
	_flush_chalets(xf, col, dat, roofs)
	var a := from_plan(-130.0, 40.0)
	var b2 := from_plan(170.0, -620.0)
	a.y = ground.at(a.x, a.z) + 34.0
	b2.y = ground.at(b2.x, b2.z) + 60.0
	_cableway(a, b2)

## A cable car from a to b2, cabins going both ways.
func _cableway(a: Vector3, b2: Vector3) -> void:
	var parts: Array = []
	for x: float in [-3.0, 3.0]:
		parts.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(a + Vector3(x, 0, 0), b2 + Vector3(x, 0, 0), 0.12), Color(0.1, 0.1, 0.11, 0.6)])
	for k in 4:
		var p := a.lerp(b2, (k + 0.15) / 3.4)
		var g := ground.at(p.x, p.z)
		if gap(p, 60.0) > 6.0:
			parts.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(p.x, g - 2.0, p.z), p + Vector3.UP * 1.0, 1.1), Color(0.5, 0.52, 0.55, 0.6), 0.0, 0.4])
			parts.append([RedlineKit.box(Vector3(8.0, 0.6, 1.0)), Transform3D(Basis(), p + Vector3.UP * 0.6), Color(0.5, 0.52, 0.55, 0.6), 0.0, 0.4])
	add_mesh(RedlineKit.build(parts), null, "Cableway")
	var cabin := RedlineKit.build([[RedlineKit.box(Vector3(2.4, 2.5, 3.4)), RedlineKit.at(0, -4.2, 0), Color(0.75, 0.04, 0.04, 0.35)], [RedlineKit.box(Vector3(2.46, 1.0, 3.46)), RedlineKit.at(0, -3.9, 0), Color(0.08, 0.12, 0.16, 0.1), 0.0, 0.6],
		[RedlineKit.box(Vector3(0.16, 3.0, 0.16)), RedlineKit.at(0, -1.5, 0), Color(0.2, 0.2, 0.22, 0.5)]])
	for k in 5:
		var node := add_mesh(cabin, null, "Gondola%d" % k)
		var off := Vector3(-3.0 if k % 2 == 0 else 3.0, 0, 0)
		var from := a if k % 2 == 0 else b2
		var to := b2 if k % 2 == 0 else a
		var tw := node.create_tween().set_loops()
		var u0 := k / 5.0
		tw.tween_method(func(u: float) -> void: node.position = from.lerp(to, fposmod(u + u0, 1.0)) + off, 0.0, 1.0, 95.0)

func _flush_chalets(xf: Array[Transform3D], col: PackedColorArray, dat: PackedColorArray, roofs: Array[Transform3D]) -> void:
	var house := RedlineKit.build([[RedlineKit.box(Vector3.ONE), RedlineKit.at(0, 0.5, 0), Color.WHITE]], shader("house", {"noise_tex": RedlineWorld.noise_texture(), "lamp_gain": 2.4}))
	scatter("Chalets", house, xf, 700.0, col, dat, false, true, 300.0)
	var roof := PrismMesh.new()
	roof.size = Vector3(1, 1, 1)
	scatter("ChaletRoofs", RedlineKit.build([[roof, RedlineKit.at(0, 0.5, 0), Color(0.88, 0.92, 1.0, 0.8)]]), roofs, 700.0, [], [], false, false, 300.0)

func _peaks() -> void:
	var far := ground_mat.duplicate() as ShaderMaterial
	storm_mats.append(far)
	far.set_shader_parameter("ground_gain", 0.6)
	far.set_shader_parameter("rock_gain", 1.35)
	far.set_shader_parameter("snow_line", 150.0)
	far.set_shader_parameter("snow_soft", 110.0)
	mountains(900.0, 2300.0, -118.0, 118.0, 20.0, 1050.0, 3, far, 1.0)
	mountains(1100.0, 2500.0, 118.0, 162.0, -60.0, 800.0, 8, far, 1.0)
	mountains(1100.0, 2500.0, 198.0, 242.0, -60.0, 860.0, 15, far, 1.0)
	mountains(2300.0, 3300.0, 150.0, 210.0, -80.0, 720.0, 21, far, 1.0)
