extends RedlineOpenWorld
## Costa Alta: a coast road at golden hour. Sea cliffs, a gallery with the sun falling through its
## arches, a white village on the hill, a stone viaduct over a cove and one long jump by the start.

const SEA_Y := 0.0
const HALF := Vector2(1500, 1360)
const WHITES: Array[Color] = [Color(0.74, 0.72, 0.68), Color(0.75, 0.68, 0.57), Color(0.72, 0.71, 0.7), Color(0.72, 0.58, 0.45), Color(0.66, 0.47, 0.36)]
const TILE := Color(0.5, 0.2, 0.1, 0.85)

var _hill := FastNoiseLite.new()
var _h_xf: Array[Transform3D] = []
var _h_col := PackedColorArray()
var _h_dat := PackedColorArray()
var _r_xf: Array[Transform3D] = []
var _r_col := PackedColorArray()
var _taken: Array[Vector3] = []  # x, z, radius of every house

func barrier(i: int, side: float) -> StringName:
	if t.in_piece(i, "tunnel"):
		return &"none"
	if t.in_piece(i, "viaduct"):
		return &"stone"
	if t.in_piece(i, "town"):
		return &"stone"
	var s := path.dists[i]
	if s > path.length - 80.0 or s < 120.0:
		return &"concrete"
	return &"rail" if side > 0.0 or fposmod(s, 330.0) > 90.0 else &"stone"  # low steel keeps the sea in sight

func chevron_color() -> Color:
	return Color(1.0, 0.95, 0.9, 0.4)

func probe_spots() -> PackedFloat32Array:
	var tun := def.piece("tunnel")
	return PackedFloat32Array([float(tun["from"]) + 80.0, float(tun["from"]) + 220.0])

## Metres inland from the shore at a plan point (negative = sea). West, south and east are water, with
## a cove under the viaduct.
func inland(x: float, z: float) -> float:
	var wob := 7.0 * sin(x * 0.031 + z * 0.02) + 5.0 * sin(x * 0.083 - z * 0.05)
	var south := _along(SOUTH, x) + wob - z
	var west := x - _along(WEST, z) + wob
	var east := 640.0 + 18.0 * sin(z * 0.021) - x
	var cove := Vector2((x - 590.0) * 0.72, z + 40.0).length() - 112.0
	return minf(minf(south, west), minf(east, cove))

## The shore follows the road: (along, shore) points in plan metres.
const SOUTH: Array[Vector2] = [Vector2(-640, 170), Vector2(-470, 208), Vector2(-250, 280), Vector2(60, 337), Vector2(330, 312), Vector2(520, 200), Vector2(700, 60)]
const WEST: Array[Vector2] = [Vector2(-700, -560), Vector2(-330, -524), Vector2(-90, -604), Vector2(150, -536), Vector2(300, -400)]

static func _along(pts: Array[Vector2], v: float) -> float:
	if v <= pts[0].x:
		return pts[0].y
	for k in pts.size() - 1:
		if v < pts[k + 1].x:
			return lerpf(pts[k].y, pts[k + 1].y, smoothstep(pts[k].x, pts[k + 1].x, v))
	return pts[-1].y

func shape(wx: float, wz: float) -> float:
	var x := wx + def.plan_origin.x
	var z := wz + def.plan_origin.y
	var d := inland(x, z)
	if d < -30.0:
		return -16.0
	var n := _hill.get_noise_2d(x, z)
	var cliff := smoothstep(-4.0, 14.0, d + n * 9.0)
	var rise := 13.0 + clampf(d, 0.0, 420.0) * 0.1
	rise += 12.0 * exp(-(Vector2(x - 20.0, z + 470.0)).length_squared() / 60000.0)
	rise += maxf(0.0, -z - 540.0) * 0.3
	return lerpf(-14.0, rise + n * 15.0, cliff)

func rule(i: int) -> Dictionary:
	if t.in_piece(i, "viaduct"):
		return {"clear": 9.0, "up": 1.5}
	if t.in_piece(i, "tunnel", 4.0):
		return {"open": -1.0, "roof": TUBE + 4.0, "up": 1.6, "shelf": 1.0}
	if t.in_piece(i, "town"):
		return {"up": 0.55, "down": 0.5, "shelf": 6.0}
	if path.dists[i] < 540.0 or path.dists[i] > 2360.0:
		return {"up": 1.25, "down": 1.1, "view": -1.0}
	return {"up": 1.25, "down": 1.1}

func dress() -> void:
	_hill.seed = 21
	_hill.frequency = 0.006
	_hill.fractal_octaves = 4
	ground_mat = shader("terrain", {"ground_tex": load("res://assets/textures/aerial_grass_rock/aerial_grass_rock_1k_albedo.jpg"),
		"rock_tex": load("res://assets/textures/sandstone_cracks/sandstone_cracks_1k_albedo.jpg"), "rock_normal": load("res://assets/textures/sandstone_cracks/sandstone_cracks_1k_normal.jpg"),
		"noise_tex": RedlineWorld.noise_texture(), "ground_a": Color(0.95, 0.86, 0.55), "ground_b": Color(0.62, 0.72, 0.42), "ground_gain": 1.9,
		"rock_tint": Color(1.0, 0.84, 0.7), "rock_gain": 0.95, "beach": SEA_Y + 1.5})
	open_country(HALF, 7.5, shape, rule)
	ground.build(self, ground_mat, SEA_Y - 6.0, 0.0)
	verges(func(i: int, side: float) -> float:
		if t.in_piece(i, "viaduct"):
			return 0.0
		if t.in_piece(i, "tunnel", 3.0):
			return 0.0 if side > 0.0 else 9.0
		return 13.0)
	_sea()
	gallery(def.piece("tunnel"), Color(0.72, 0.62, 0.5), Color(1.0, 0.72, 0.45), Color(1.0, 0.78, 0.55))
	viaduct(def.piece("viaduct"), Color(0.72, 0.6, 0.46, 1.0), 26.0, 9.0)
	_town()
	_trees()
	_stage()
	_offshore()

func _sea() -> void:
	_water_at(SEA_Y)
	# Surf where the rocks stand in the water.
	var foam: Array[Transform3D] = []
	for x in range(-660, 700, 14):
		for z in range(-560, 420, 14):
			var d := inland(x, z)
			if absf(d + 3.0) < 6.5:
				var p := from_plan(x + rng.randf_range(-5, 5), z + rng.randf_range(-5, 5), SEA_Y + 0.12)
				foam.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(rng.randf_range(12, 24), 1, rng.randf_range(6, 11))), p))
	_surf(foam)

func _surf(foam: Array[Transform3D]) -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE
	pm.material = shader("foam", {"noise_tex": RedlineWorld.noise_texture()})
	scatter("Surf", pm, foam, 620.0, [], [], false, false, 300.0)

func _water_at(level: float) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(6000, 6000)
	plane.subdivide_width = 6
	plane.subdivide_depth = 6
	var water := shader("water", {"noise_tex": RedlineWorld.noise_texture(), "deep": Color(0.0, 0.055, 0.1), "shallow": Color(0.0, 0.16, 0.2),
		"ripple": 0.5, "scale": 0.028, "sun_dir": to_sun, "sun_color": Color(1.0, 0.62, 0.3), "glitter": 5.0})
	add_mesh(plane, water, "Sea").position.y = level

# ------------------------------------------------------------------ the village

func _clash(p: Vector3, r: float) -> bool:
	for q in _taken:
		if Vector2(q.x - p.x, q.y - p.z).length() < q.z + r:
			return true
	return false

func _house(p: Vector3, yaw: float, w: float, d: float, h: float, tiled: bool, col: Color) -> void:
	var b := Basis(Vector3.UP, yaw)
	var low := INF
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			var c := p + b * Vector3(x * w, 0, z * d)
			low = minf(low, ground.at(c.x, c.z))
	var foot := Vector3(p.x, low - 0.6, p.z)
	var top := maxf(h, ground.at(p.x, p.z) - low + 3.6)
	_h_xf.append(Transform3D(b * Basis.from_scale(Vector3(w, top, d)), foot))
	_h_col.append(col)
	_h_dat.append(Color(rng.randf(), rng.randf(), 0.3, 1))
	if tiled:
		_r_xf.append(Transform3D(b * Basis.from_scale(Vector3(w + 0.9, 1.9 + rng.randf() * 0.8, d + 0.9)), foot + Vector3.UP * top))
		_r_col.append(Color(1, 1, 1).lerp(Color(1.35, 1.1, 0.9), rng.randf()))
	else:  # flat roof with a parapet and a stair room
		_h_xf.append(Transform3D(b * Basis.from_scale(Vector3(w + 0.3, 0.55, d + 0.3)), foot + Vector3.UP * top))
		_h_col.append(col)
		_h_dat.append(Color(rng.randf(), rng.randf(), 0.0, 0))
		if rng.randf() < 0.5:
			_h_xf.append(Transform3D(b * Basis.from_scale(Vector3(w * 0.4, 2.4, d * 0.4)), foot + b * Vector3(w * 0.2, 0, d * 0.2) + Vector3.UP * top))
			_h_col.append(col)
			_h_dat.append(Color(rng.randf(), rng.randf(), 0.3, 0))

func _town() -> void:
	var sp := span(def.piece("town"))
	for row in 6:
		for side: float in [-1.0, 1.0]:
			var i := sp.x + 4
			while i < sp.y - 4:
				var out := 2.0 + row * 12.5 + rng.randf_range(0.0, 1.2 + row)
				var w := rng.randf_range(6.5, 11.5)
				var d := rng.randf_range(6.5, 9.5)
				var k := posmod(i, path.count())
				var p := edge(k, side, out + d * 0.5)
				i += int(w * 0.5 + rng.randf_range(1.0, 3.0 + row * 1.6))
				var r := maxf(w, d) * 0.56
				if gap(p, 40.0) < d * 0.5 + 0.9 or _clash(p, r):
					continue
				_taken.append(Vector3(p.x, p.z, r * 0.94))
				var yaw := path.heading_at(path.dists[k]) + PI * 0.5 + rng.randf_range(-0.1, 0.1) * (1.0 + row)
				_house(p, yaw, w, d, rng.randf_range(6.0, 11.5) if row == 0 else rng.randf_range(4.0, 9.5), rng.randf() < 0.55, WHITES[mini(rng.randi() % 7, 4) if row > 0 else rng.randi() % 5])
				if row == 0 and to_sun.dot(path.right_at(k) * side) > 0.1:
					cast_shade(p, 7.0, w * 0.5)
	# A church with a bell tower and a dome over the roofs.
	var c := posmod(sp.x + int((sp.y - sp.x) * 0.52), path.count())
	for side: float in [1.0, -1.0]:
		var at := edge(c, side, 34.0)
		if gap(at, 60.0) < 16.0:
			continue
		_church(Transform3D(facing(c), Vector3(at.x, ground.at(at.x, at.z), at.z)))
		_taken.append(Vector3(at.x, at.z, 15.0))
		break
	# More houses spill down the seaward and landward slopes.
	for k in 420:
		var x := rng.randf_range(-330, 420)
		var z := rng.randf_range(-640, -120)
		var p := from_plan(x, z)
		var r := 5.6
		if inland(x, z) < 45.0 or gap(p, 60.0) < 9.0 or _clash(p, r) or exp(-Vector2(x - 30.0, z + 420.0).length_squared() / 52000.0) < rng.randf():
			continue
		if ground.normal(p.x, p.z).y < 0.8:
			continue
		_taken.append(Vector3(p.x, p.z, r))
		_house(p, rng.randf() * TAU, rng.randf_range(6.5, 10.5), rng.randf_range(6.0, 9.0), rng.randf_range(3.6, 8.0), rng.randf() < 0.6, WHITES[rng.randi() % 5])
	_flush_village()
	# Bunting from roof to roof.
	var hung: Array[Transform3D] = []
	for i in range(sp.x + 30, sp.y - 20, 17):
		var k := posmod(i, path.count())
		hung.append(Transform3D(facing(k) * Basis.from_scale(Vector3(t.wall_line(k) + 2.5, 1, 1)), path.positions[k] + Vector3.UP * 8.2))
	scatter("Bunting", _bunting(), hung, 260.0)
	# Arches of masonry over the street into and out of the village.
	for e: int in [sp.x + 6, sp.y - 6]:
		var i := posmod(e, path.count())
		var w := t.wall_line(i)
		var wall := Color(0.76, 0.66, 0.52, 0.95)
		var parts: Array = []
		for x: float in [-1.0, 1.0]:
			parts.append([RedlineKit.box(Vector3(3.6, 12.0, 4.0)), RedlineKit.at(x * (w + 1.9), 4.5, 0), wall])
			parts.append([RedlineKit.box(Vector3(5.2, 1.6, 3.6)), RedlineKit.at(x * (w - 1.2), 7.6, 0, Basis(Vector3.BACK, -x * 0.75)), wall])
			parts.append([RedlineKit.box(Vector3(4.2, 0.7, 4.6)), RedlineKit.at(x * (w + 1.9), 10.8, 0), wall.lightened(0.15)])
		parts.append([RedlineKit.box(Vector3(w * 2.0 + 0.4, 2.6, 3.6)), RedlineKit.at(0, 9.6, 0), wall])
		for k in int(w):
			parts.append([RedlineKit.box(Vector3(1.0, 0.9, 3.8)), RedlineKit.at(-w + 1.0 + k * 2.0, 11.3, 0), wall.lightened(0.08)])
		add_mesh(RedlineKit.build(parts), null, "Gate%d" % i, 700.0, true).transform = Transform3D(facing(i), path.positions[i])
		cast_shade(edge(i, 1.0, 2.0), 11.0, 5.0)

func _church(xf: Transform3D) -> void:
	var wall := Color(0.86, 0.83, 0.76, 0.9)
	var st := Color(0.62, 0.5, 0.38, 0.9)
	var parts: Array = [[RedlineKit.box(Vector3(12, 14, 22)), RedlineKit.at(0, 5, 0), wall], [RedlineKit.box(Vector3(6, 34, 6)), RedlineKit.at(9.5, 13, 8), wall],
		[RedlineKit.box(Vector3(6.8, 0.8, 6.8)), RedlineKit.at(9.5, 23, 8), st], [RedlineKit.box(Vector3(6.8, 0.8, 6.8)), RedlineKit.at(9.5, 30.2, 8), st],
		[RedlineKit.tube(4.2, 0.1, 6.0, 4), RedlineKit.at(9.5, 33.4, 8, Basis(Vector3.UP, PI * 0.25)), TILE],
		[RedlineKit.tube(5.2, 5.2, 4.0, 16), RedlineKit.at(0, 13.5, -3), wall], [ThemeKit.sphere(5.4, -1.0, 18), RedlineKit.at(0, 15.5, -3), Color(0.08, 0.27, 0.42, 0.35)],
		[RedlineKit.box(Vector3(0.3, 3.0, 0.3)), RedlineKit.at(0, 22, -3), st], [RedlineKit.box(Vector3(13, 1.0, 23)), RedlineKit.at(0, 12.2, 0), st]]
	for q: Vector2 in [Vector2(0, 1), Vector2(1, 0)]:  # bell openings
		parts.append([RedlineKit.box(Vector3(6.1 if q.x > 0.0 else 2.0, 4.0, 6.1 if q.y > 0.0 else 2.0)), RedlineKit.at(9.5, 26.6, 8), Color(0.05, 0.045, 0.04, 0.9)])
	var mi := add_mesh(RedlineKit.build(parts), null, "Church", 0.0, true)
	mi.transform = xf

func _flush_village() -> void:
	var house := RedlineKit.build([[RedlineKit.box(Vector3.ONE), RedlineKit.at(0, 0.5, 0), Color.WHITE]], shader("house", {"noise_tex": RedlineWorld.noise_texture(), "lamp_gain": 1.6}))
	scatter("Houses", house, _h_xf, 900.0, _h_col, _h_dat, false, true, 200.0)
	scatter("Roofs", _roof_mesh(), _r_xf, 900.0, _r_col, [], false, false, 200.0)

## A string of pennants, x -1..1, sagging 2 m.
static func _bunting() -> ArrayMesh:
	var line: Array = []
	var tri := PrismMesh.new()
	tri.size = Vector3(0.62, 0.7, 0.03)
	for k in 26:
		var u := (k + 0.5) / 26.0 * 2.0 - 1.0
		line.append([tri, RedlineKit.at(u, -2.0 * (1.0 - u * u), 0, Basis(Vector3.BACK, PI) * Basis.from_scale(Vector3(0.09, 1, 1))), [Color(0.75, 0.05, 0.05, 0.8), Color(0.92, 0.75, 0.1, 0.8), Color(0.02, 0.3, 0.6, 0.8), Color(0.9, 0.88, 0.84, 0.8)][k % 4], 0.15])
	return RedlineKit.build(line)

## Unit gable roof, ridge along x.
func _roof_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(-0.5, 0, -0.5)
	var b := Vector3(0.5, 0, -0.5)
	var c := Vector3(0.5, 0, 0.5)
	var d := Vector3(-0.5, 0, 0.5)
	var e := Vector3(-0.42, 1, 0)
	var f := Vector3(0.42, 1, 0)
	var k := 0
	for q: Vector3 in [a, b, f, a, f, e, c, d, e, c, e, f, d, a, e, b, c, f]:
		st.set_color(TILE)
		st.set_uv2(Vector2(1.0 if k >= 12 else 0.0, 0.0))  # the last two faces are the gable ends
		st.add_vertex(q)
		k += 1
	st.generate_normals()
	var m := st.commit()
	m.surface_set_material(0, shader("roof", {"noise_tex": RedlineWorld.noise_texture()}))
	return m

# ------------------------------------------------------------------ trees and people

func _trees() -> void:
	tree_mat.set_shader_parameter("gain", 1.5)
	# Cypresses stand in rows by the road; olives and pines over the hills.
	for i in range(0, path.count(), 6):
		if t.in_piece(i, "tunnel", 14.0) or t.in_piece(i, "viaduct", 6.0):
			continue
		for side: float in [-1.0, 1.0]:
			if side > 0.0 and (path.dists[i] < 100.0 or path.dists[i] > path.length - 90.0):
				continue  # the stands
			var row := fposmod(path.dists[i], 420.0) < 190.0
			if side < 0.0 and not t.in_piece(i, "town"):
				row = row and fposmod(path.dists[i], 840.0) > 420.0
			if not row or rng.randf() < 0.12:
				continue
			var p := edge(i, side, rng.randf_range(2.6, 3.6))
			if gap(p, 30.0) < 1.6 or _clash(p, 0.6):
				continue
			p.y = minf(ground.at(p.x, p.z), path.positions[i].y) - 0.2
			tree("cypress_a" if rng.randf() < 0.6 else "cypress_b", p, rng.randf_range(0.62, 0.95), Color(0.85, 0.95, 0.75))
	for k in 5200:
		var x := rng.randf_range(-640, 680)
		var z := rng.randf_range(-670, 350)
		var d := inland(x, z)
		if d < 14.0:
			continue
		var p := from_plan(x, z)
		var clump := _hill.get_noise_2d(x * 2.3 + 500.0, z * 2.3)
		if clump < -0.08 or gap(p, 24.0) < 4.5 or _clash(p, 1.5) or ground.normal(p.x, p.z).y < 0.72:
			continue
		p.y = ground.at(p.x, p.z) - 0.1
		var pick := rng.randf()
		if pick > 0.35:  # trees keep company
			for _m in 2:
				var q := p + Vector3(rng.randf_range(-9, 9), 0, rng.randf_range(-9, 9))
				if gap(q, 24.0) > 5.0 and not _clash(q, 1.5):
					q.y = ground.at(q.x, q.z) - 0.1
					tree("olive" if pick < 0.75 else "pine", q, rng.randf_range(0.8, 1.5) if pick < 0.75 else rng.randf_range(0.5, 0.9), Color(0.82, 0.95, 0.72), gap(q, 24.0) < 20.0)
		if pick < 0.6:
			tree("olive", p, rng.randf_range(1.0, 1.9), Color(0.82, 0.92, 0.72), gap(p, 24.0) < 20.0)
		elif pick < 0.8:
			tree("cypress_a", p, rng.randf_range(0.5, 0.9), Color(0.85, 0.95, 0.75), gap(p, 24.0) < 20.0)
		else:
			tree("pine", p, rng.randf_range(0.7, 1.1), Color(0.95, 1.15, 0.8), gap(p, 24.0) < 20.0)
	flush_trees(520.0, 3)

## Start straight, jump and corner dressing: stands, flags, boards.
func _stage() -> void:
	grandstand(10.0, 1.0)
	grandstand(50.0, 1.0)
	grandstand(-75.0, 1.0)
	var pole := RedlineKit.build([[RedlineKit.tube(0.07, 0.05, 7.5, 6), RedlineKit.at(0, 3.75, 0), Color(0.75, 0.75, 0.78, 0.4), 0.0, 0.6]])
	var cloth := QuadMesh.new()
	cloth.size = Vector2(1.5, 3.6)
	cloth.subdivide_width = 4
	cloth.subdivide_depth = 2
	cloth.material = shader("flag", {})
	var poles: Array[Transform3D] = []
	var flags: Array[Transform3D] = []
	var cols := PackedColorArray()
	var hues: Array[Color] = [Color(0.02, 0.25, 0.6), Color(0.95, 0.45, 0.05), Color(0.9, 0.88, 0.82), Color(0.75, 0.04, 0.05)]
	var jump := float(def.piece("jump")["from"])
	for run: Array in [[-90.0, 170.0, 10.0], [jump - 70.0, jump + 90.0, 10.0]]:
		var s: float = run[0]
		var k := 0
		while s < float(run[1]):
			var i := path.index_at(s)
			for side: float in [-1.0, 1.0]:
				var p := edge(i, side, 0.9)
				poles.append(Transform3D(facing(i), p))
				flags.append(Transform3D(facing(i) * Basis(Vector3.UP, 0.25), p + Vector3.UP * 5.6 + facing(i) * Vector3(0.8, 0, 0)))
				cols.append(hues[(k + int(side > 0.0)) % 4])
			s += float(run[2])
			k += 1
	scatter("FlagPoles", pole, poles, 360.0)
	scatter("Flags", cloth, flags, 360.0, cols)
	# Boards of the series' sponsors by the braking zones and over the jump.
	var signs := shader("board", {"atlas": load("res://assets/textures/redline/signs.jpg")})
	var fr := Color(0.16, 0.17, 0.19, 0.5)
	var at := 0
	for e: Array in [[jump, 7], [420.0, 1], [1010.0, 4], [1880.0, 0], [path.length - 330.0 if jump < 100.0 else 260.0, 2]]:
		var i := path.index_at(e[0])
		if t.covered_at(i):
			continue
		var w := t.wall_line(i) + 1.0
		var parts: Array = [[RedlineKit.box(Vector3(w * 2.0, 0.4, 0.5)), RedlineKit.at(0, 7.6, 0), fr, 0.0, 0.5], [RedlineKit.box(Vector3(w * 2.0, 0.4, 0.5)), RedlineKit.at(0, 11.6, 0), fr, 0.0, 0.5]]
		for side: float in [-1.0, 1.0]:
			parts.append([RedlineKit.box(Vector3(0.6, 14.0, 0.7)), RedlineKit.at(side * w, 5.0, 0), fr, 0.0, 0.5])
		var b := QuadMesh.new()
		b.size = Vector2(w * 0.96, 3.7)
		for x: float in [-0.5, 0.5]:
			var m := add_mesh(b, signs.duplicate(), "Board%d_%d" % [at, int(x + 1.0)], 520.0)
			var cell := (int(e[1]) + int(x > 0.0) * 3) % 8
			(m.material_override as ShaderMaterial).set_shader_parameter("cell", Vector4((cell % 2) * 0.25, (cell / 2) * 0.25, 0.25, 0.25))
			m.transform = Transform3D(facing(i), path.positions[i] + facing(i) * Vector3(x * w * 0.98, 9.6, 0.3))
		add_mesh(RedlineKit.build(parts), null, "BoardFrame%d" % at, 520.0, true).transform = Transform3D(facing(i), path.positions[i])
		at += 1

## Out at sea and up in the air: sails, a lighthouse, islands, balloons, mountains inland.
static func _boat() -> ArrayMesh:
	var white := Color(0.9, 0.88, 0.84, 0.6)
	var sail := PrismMesh.new()
	sail.size = Vector3(5.0, 11.0, 0.12)
	sail.left_to_right = 0.12
	var boat := RedlineKit.build([[RedlineKit.box(Vector3(9.0, 1.3, 2.6)), RedlineKit.at(0, 0.6, 0), white], [RedlineKit.box(Vector3(3.2, 0.9, 1.8)), RedlineKit.at(-0.6, 1.6, 0), Color(0.25, 0.16, 0.09, 0.6)],
		[sail, RedlineKit.at(1.6, 7.4, 0), Color(0.95, 0.92, 0.86, 0.9), 0.08], [RedlineKit.tube(0.1, 0.07, 14.0, 5), RedlineKit.at(-0.5, 7.4, 0), Color(0.4, 0.4, 0.42, 0.5)]])
	return boat

func _offshore() -> void:
	var boats: Array[Transform3D] = []
	for k in 46:
		var p := from_plan(rng.randf_range(-1100, 950), rng.randf_range(400, 900), SEA_Y - 0.2) if k % 2 == 0 else from_plan(rng.randf_range(-1200, -690), rng.randf_range(-600, 500), SEA_Y - 0.2)
		boats.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, 0.08) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.9, 1.8)), p))
	scatter("Boats", _boat(), boats, 0.0)
	var lx := from_plan(150.0, 402.0)
	_lighthouse(Vector3(lx.x, SEA_Y, lx.z))
	_balloons([[-60.0, -90.0, 150.0, 0.03], [230.0, -40.0, 190.0, 0.58], [-300.0, 60.0, 210.0, 0.95], [420.0, -420.0, 175.0, 0.12], [-120.0, 480.0, 160.0, 0.5], [60.0, -640.0, 230.0, 0.8]])
	var far := ground_mat.duplicate() as ShaderMaterial
	storm_mats.append(far)
	far.set_shader_parameter("ground_a", Color(0.42, 0.45, 0.4))
	far.set_shader_parameter("ground_b", Color(0.3, 0.38, 0.32))
	far.set_shader_parameter("rock_gain", 0.8)
	far.set_shader_parameter("bands", 0.35)
	mountains(1000.0, 2600.0, -66.0, 82.0, -30.0, 640.0, 5, far, 1.3)
	mountains(1700.0, 2500.0, 200.0, 244.0, -40.0, 260.0, 9, far, 1.0)
	mountains(1900.0, 2600.0, 118.0, 150.0, -40.0, 220.0, 12, far, 1.0)

func _lighthouse(at: Vector3) -> void:
	var white := Color(0.9, 0.88, 0.84, 0.6)
	var rock := ThemeKit.sphere(1.0, -1.0, 9)
	var red := Color(0.62, 0.06, 0.04, 0.6)
	var house: Array = [[rock, RedlineKit.at(0, 0, 0, Basis.from_scale(Vector3(24, 9, 20))), Color(0.42, 0.34, 0.27, 0.95)]]
	for k in 5:
		house.append([RedlineKit.tube(3.6 - k * 0.32, 3.28 - k * 0.32, 6.0, 14), RedlineKit.at(0, 11.0 + k * 6.0, 0), white if k % 2 == 0 else red])
	house.append([RedlineKit.tube(2.9, 2.9, 0.5, 14), RedlineKit.at(0, 38.2, 0), red])
	house.append([RedlineKit.tube(1.5, 1.5, 2.6, 10), RedlineKit.at(0, 39.6, 0), Color(1.0, 0.85, 0.5, 0.2), 5.0])
	house.append([RedlineKit.tube(2.0, 0.1, 1.8, 12), RedlineKit.at(0, 41.8, 0), red])
	add_mesh(RedlineKit.build(house), null, "Lighthouse", 0.0).position = at

## Hot-air balloons: [x, z, height, hue].
func _balloons(spots: Array) -> void:
	var skin := ThemeKit.sphere(1.0, -1.0, 16)
	var k2 := 0
	for q: Array in spots:
		var c := Color.from_hsv(q[3], 0.85, 0.85)
		c.a = 0.8
		var parts: Array = [[skin, RedlineKit.at(0, 0, 0, Basis.from_scale(Vector3(9, 10, 9))), c, 0.12], [skin, RedlineKit.at(0, 0, 0, Basis.from_scale(Vector3(9.06, 2.0, 9.06))), Color(0.92, 0.88, 0.8, 0.8), 0.1],
			[RedlineKit.tube(1.4, 5.6, 6.0, 14), RedlineKit.at(0, -10.6, 0), c, 0.12], [RedlineKit.box(Vector3(2.0, 1.6, 2.0)), RedlineKit.at(0, -17.0, 0), Color(0.3, 0.18, 0.08, 0.9)]]
		add_mesh(RedlineKit.build(parts), null, "Balloon%d" % k2).position = from_plan(q[0], q[1], q[2])
		k2 += 1
