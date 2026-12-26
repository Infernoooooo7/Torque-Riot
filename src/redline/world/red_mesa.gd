extends RedlineOpenWorld
## Red Mesa: high desert in the last sun. Out of a roadside town, under rock arches, down a slot canyon
## with walls close enough to touch, round the rim of the tableland and back over the canyon on a steel arch.

const HALF := Vector2(1700, 1560)
const FLOOR_Y := 12.0  ## m: the plain
const TABLE_Y := 53.0  ## m: the tableland the slot is cut into
const SLOT_H := 31.0  ## m the slot's walls stand over the road
const ROCK := Color(0.62, 0.27, 0.15, 0.95)
const STEEL := Color(0.86, 0.36, 0.12, 0.5)

var _n := FastNoiseLite.new()
var _relief := FastNoiseLite.new()
var _cross := Vector2.ZERO  ## plan: where the arch crosses the slot
var _taken: Array[Vector3] = []

func barrier(i: int, side: float) -> StringName:
	if t.in_piece(i, "slot"):
		return &"none"
	if t.in_piece(i, "bridge_arch"):
		return &"railing"
	var s := path.dists[i]
	if s > path.length - 110.0 or s < 130.0:
		return &"concrete"
	if t.in_piece(i, "rim"):
		return &"rail"
	return &"rail" if fposmod(s, 420.0) > 150.0 else (&"stone" if side < 0.0 else &"rail")

func chevron_color() -> Color:
	return Color(1.0, 0.92, 0.8, 0.4)

func probe_spots() -> PackedFloat32Array:
	var q := def.piece("slot")
	return PackedFloat32Array([float(q["from"]) + 90.0, float(q["from"]) + 230.0, float(q["to"]) - 90.0])

func shape(wx: float, wz: float) -> float:
	var x := wx + def.plan_origin.x
	var z := wz + def.plan_origin.y
	var n := _n.get_noise_2d(x, z)
	var h := FLOOR_Y + lerpf(0.0, 34.0, smoothstep(230.0, -260.0, z)) + n * 7.0
	# Tablelands: flat tops, a ledge half way, cliffs between.
	var m := _n.get_noise_2d(x * 0.42 + 900.0, z * 0.42)
	h += 24.0 * smoothstep(0.10, 0.15, m) + 26.0 * smoothstep(0.22, 0.27, m)
	var d := Vector2(x, z).distance_to(_cross)
	h = lerpf(h, TABLE_Y + n * 5.0, smoothstep(300.0, 150.0, d))
	# A wash runs away from the bridge on either side of the slot.
	h -= 20.0 * exp(-pow((x - _cross.x) * 0.45 - (z - _cross.y) * 0.9, 2.0) / 900.0) * smoothstep(300.0, 60.0, d)
	var out := maxf(absf(x) - 620.0, absf(z) - 560.0)
	return h + maxf(0.0, out) * 0.05

func rule(i: int) -> Dictionary:
	if t.in_piece(i, "bridge_arch"):
		return {"clear": 9.0, "up": 0.9}
	if t.in_piece(i, "slot"):
		return {"up": 3.4, "down": 0.8}
	if t.in_piece(i, "rim"):
		return {"up": 1.6, "down": 1.5}
	return {"up": 1.0, "down": 0.6}

func dress() -> void:
	_n.seed = 34
	_n.frequency = 0.0052
	_n.fractal_octaves = 4
	_relief.seed = 8
	_relief.frequency = 0.034
	_relief.fractal_octaves = 3
	_cross = plan(path.pos_at((float(def.piece("bridge_arch")["from"]) + float(def.piece("bridge_arch")["to"])) * 0.5))
	ground_mat = shader("terrain", {"ground_tex": load("res://assets/textures/aerial_sand/aerial_sand_albedo.jpg"), "ground_normal": load("res://assets/textures/aerial_sand/aerial_sand_normal.jpg"), "ground_orm": load("res://assets/textures/aerial_sand/aerial_sand_orm.jpg"),
		"rock_tex": load("res://assets/textures/sandstone_cracks/sandstone_cracks_albedo.jpg"), "rock_normal": load("res://assets/textures/sandstone_cracks/sandstone_cracks_normal.jpg"), "rock_orm": load("res://assets/textures/sandstone_cracks/sandstone_cracks_orm.jpg"),
		"noise_tex": SurfaceValues.NOISE, "ground_a": Color(0.84, 0.76, 0.7), "ground_b": Color(0.72, 0.63, 0.58), "ground_gain": 1.05,
		"rock_tint": Color(0.8, 0.74, 0.7), "rock_gain": 1.05, "bands": 1.0})
	open_country(HALF, 8.0, shape, rule)
	ground.build(self, ground_mat, -200.0, 0.0)
	verges(func(i: int, _side: float) -> float:
		return 0.0 if t.in_piece(i, "bridge_arch") or t.in_piece(i, "slot") else 13.0)
	_slot()
	_steel_arch(def.piece("bridge_arch"))
	for e: Array in [[float(def.piece("slot")["from"]) - 95.0, 3], [float(def.piece("rim")["from"]) + 210.0, 5], [float(def.piece("rim")["to"]) + 190.0, 9], [path.length - 330.0, 14]]:
		_rock_arch(path.index_at(e[0]), e[1])
	_buttes()
	_town()
	_plants()
	grass(0.34, 0.2, Color(1.0, 0.9, 0.55))
	_stage()
	_far_off()
	var g := Gradient.new()
	g.set_color(0, Color(0.95, 0.72, 0.52, 0.32))
	g.set_color(1, Color(1.0, 0.86, 0.7, 0.16))
	drifting(70, Vector2(0.09, 0.09), g, Vector3(5.0, 0.4, 2.0), 90.0, 3.0)

# ------------------------------------------------------------------ rock

func _slot() -> void:
	var sp := span(def.piece("slot"))
	var room := {}
	for i in range(sp.x, sp.y + CHUNK, 2):
		room[i] = headroom(i)
	for side: float in [-1.0, 1.0]:
		cliff("Slot", sp.x, sp.y, side, func(k: int) -> float:
			return minf(SLOT_H + 5.0 * _n.get_noise_1d(k * 3.0 + side * 90.0), float(room.get(k - posmod(k - sp.x, 2), INF)) - 7.0), _relief)
	light.shade(float(def.piece("slot")["from"]) + 12.0, float(def.piece("slot")["to"]) - 12.0, 0.36, 26.0)
	# Sun that finds its way in lies in bars across the road, and the walls throw it back red.
	var s := float(def.piece("slot")["from"]) + 26.0
	var k := 0
	while s < float(def.piece("slot")["to"]) - 20.0:
		light.pool(s, 0.5 + 0.3 * sin(k * 1.7), 9.0 + 4.0 * sin(k * 0.9), 0.55, sunlight(Color(1.0, 0.62, 0.36) * 0.75))
		light.pool(s + 14.0, 0.5, 20.0, 1.4, sunlight(Color(1.0, 0.4, 0.2) * 0.12))
		for side: float in [-1.0, 1.0]:
			light.mirror(side, s, s + 10.0, 6.0, 26.0, sunlight(Color(0.95, 0.42, 0.2) * 0.8))
		s += 31.0
		k += 1

## A natural arch over the road: an uneven ring of rock with its feet in the ground.
func _rock_arch(i: int, seed_value: int) -> void:
	var f := FastNoiseLite.new()
	f.seed = seed_value
	f.frequency = 0.07
	f.fractal_octaves = 3
	const RINGS := 30
	const ROUND := 14
	var w := t.wall_line(i) + 11.0
	var high := 19.0 + (seed_value % 4) * 1.8
	var xf := Transform3D(facing(i) * Basis(Vector3.UP, 0.16 * sin(seed_value)), path.positions[i])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in RINGS + 1:
		var a := lerpf(-0.42, PI + 0.42, float(r) / RINGS)
		var c := Vector3(cos(a) * w, sin(a) * high, sin(a * 2.0 + seed_value) * 2.0)
		var outwards := Vector3(cos(a) / w, sin(a) / high, 0).normalized()
		var foot := pow(absf(cos(a)), 2.0)
		for q in ROUND:
			var b := TAU * q / ROUND
			var dir := outwards * cos(b) + Vector3.BACK * sin(b)
			var thick := lerpf(3.9, 7.0, foot) * (1.0 + (0.35 if cos(b) > 0.0 else 0.0))
			thick += f.get_noise_3d(c.x * 1.4 + dir.x * 7.0, c.y * 2.4 + dir.y * 7.0, dir.z * 9.0 + seed_value * 20.0) * 3.4
			st.add_vertex(xf * (c + dir * maxf(thick, 2.0) * Vector3(1, 1, 1.35)))
	for r in RINGS:
		for q in ROUND:
			var v := r * ROUND + q
			var u := r * ROUND + (q + 1) % ROUND
			for e: int in [v, u, v + ROUND, u, u + ROUND, v + ROUND]:
				st.add_index(e)
	st.generate_normals()
	add_mesh(st.commit(), ground_mat, "RockArch%d" % i, 1200.0, true)
	light.shade(path.dists[i] - 7.0, path.dists[i] + 7.0, 0.55, 5.0)
	cast_shade(path.positions[i] + path.right_at(i) * w, high, 6.0)

## Towers and fins of rock standing free of the tableland.
func _buttes() -> void:
	var spots: Array = []
	for k in 900:
		if spots.size() >= 34:
			break
		var a := rng.randf() * TAU
		var d := rng.randf_range(80.0, 1250.0)
		var x := cos(a) * d
		var z := sin(a) * d
		var p := from_plan(x, z)
		var r := rng.randf_range(16.0, 34.0) * (1.0 if d < 620.0 else 1.9)
		var close := gap(p, 80.0)
		if close < r * 1.75 + 6.0 or Vector2(x, z).distance_to(_cross) < 190.0 or _clash(p, r * 1.6) or absf(p.x) > HALF.x * 0.46 or absf(p.z) > HALF.y * 0.46:
			continue
		_taken.append(Vector3(p.x, p.z, r * 1.6))
		spots.append([p, r, rng.randf_range(38.0, 78.0) * (1.0 if d < 620.0 else 1.7)])
	var groups := {}
	for e: Array in spots:
		var p: Vector3 = e[0]
		var key := Vector2i(signi(int(p.x)), signi(int(p.z)))
		if not groups.has(key):
			var fresh := SurfaceTool.new()
			fresh.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[key] = [fresh, 0]
		groups[key][1] = butte(groups[key][0], groups[key][1], Vector3(p.x, ground.at(p.x, p.z), p.z), e[1], e[2], rng.randf() * 100.0, _relief, _lowest(p, e[1]))
	for key: Vector2i in groups:
		var st: SurfaceTool = groups[key][0]
		st.generate_normals()
		add_mesh(st.commit(), ground_mat, "Buttes_%d_%d" % [key.x, key.y], 0.0, true)

## The lowest ground a butte of radius `r` at `p` stands on: on a slope its foot reaches down to it (2.14, one
## hung over a canyon with sky under its edge).
func _lowest(p: Vector3, r: float) -> float:
	var low := ground.at(p.x, p.z)
	for k in 24:
		var a := TAU * k / 24.0
		for part: float in [1.2, FOOT_WIDE]:
			low = minf(low, ground.at(p.x + cos(a) * r * part, p.z + sin(a) * r * part))
	return low

const FOOT_WIDE := 2.4  ## of a butte's radius, the widest its foot gets
const FOOT_DEEP := 3.0  ## m it is sunk into the lowest ground under it

const SEG := 46  ## points round a tower
const TALUS := 0.27  ## of its height: rubble leaning on the cliff
const TALUS_ROWS := 6
const LAYERS := 5  ## beds of rock, each set back from the one under it
const GULLY := 0.17  ## of its radius: how deep the weather has cut

## One tower of rock added to `st` (whose next free vertex is `base`); returns the next free vertex. `lowest`: the
## ground's height at the lowest point under it (INF: flat ground). The vertex colour is how much light reaches it (2.17).
## `points` round it: fewer where it only stands on the horizon.
static func butte(st: SurfaceTool, base: int, p: Vector3, r: float, high: float, turn: float, relief: FastNoiseLite, lowest: float = INF, points: int = SEG) -> int:
	var rows: Array[Vector3] = []  # radius, height (both shares), how much of the cliff's gullies show
	for k in TALUS_ROWS:
		var f := float(k) / (TALUS_ROWS - 1)
		rows.append(Vector3(lerpf(1.85, 1.04, 1.0 - pow(1.0 - f, 1.45)), lerpf(-0.12, TALUS, f), f * f * 0.75))
	var wide := 1.0
	var low := TALUS
	for k in LAYERS:
		var tall := (1.0 - TALUS) * (0.2 + 0.075 * relief.get_noise_2d(turn * 9.0, k * 31.0))
		var top := low + tall if k < LAYERS - 1 else 0.985
		rows.append(Vector3(wide, low + 0.004, 1.0))
		rows.append(Vector3(wide * 0.975, lerpf(low, top, 0.55), 1.0))
		rows.append(Vector3(wide * 0.985, top - 0.004, 0.9))  # the hard edge of the bed juts out
		wide *= 0.945 - 0.16 * absf(relief.get_noise_2d(k * 57.0, turn * 13.0))
		low = top
	rows.append(Vector3(wide * 0.9, 1.0, 0.5))
	rows.append(Vector3(0.0, 1.01, 0.0))
	for row in rows.size():
		var q := rows[row]
		for k in points:
			var a := TAU * k / points
			var rough := 1.0 + 0.3 * relief.get_noise_3d(cos(a) * 26.0 + turn * 40.0, sin(a) * 26.0, q.y * 8.0) + 0.2 * sin(a * 2.0 + turn)
			# ridged noise: sharp buttresses with gullies between, nearly the same from top to foot
			var cut := 1.0 - absf(relief.get_noise_3d(cos(a) * 62.0 - turn * 17.0, sin(a) * 62.0, q.y * 9.0)) * 2.6
			cut = smoothstep(0.35, 1.0, cut)
			var rr := r * q.x * rough * (1.0 - GULLY * cut * q.z)
			var y := p.y + high * q.y
			if row == 0:
				y = minf(y, lowest - FOOT_DEEP)
			elif row < rows.size() - 1:
				y += relief.get_noise_2d(a * 20.0 + turn, q.y * 11.0) * 2.5
			var light := 1.0 - 0.5 * cut * q.z
			if row >= TALUS_ROWS and row < TALUS_ROWS + LAYERS * 3:
				light *= [0.72, 0.95, 1.0][(row - TALUS_ROWS) % 3]  # the corner of the ledge it stands on is dim
			st.set_color(Color(light, light, light))
			st.add_vertex(Vector3(p.x + cos(a) * rr, y, p.z + sin(a) * rr * 0.78))
	for row in rows.size() - 1:
		for k in points:
			var a := base + row * points + k
			var b := base + row * points + (k + 1) % points
			for e: int in [a, b, a + points, b, b + points, a + points]:
				st.add_index(e)
	return base + rows.size() * points

func built_on(p: Vector3, r: float) -> bool:
	return _clash(p, r)

func _clash(p: Vector3, r: float) -> bool:
	for q in _taken:
		if Vector2(q.x - p.x, q.y - p.z).length() < q.z + r:
			return true
	return false

# ------------------------------------------------------------------ the bridge

## A steel arch standing over the road, its deck hung from it, right across the slot canyon.
func _steel_arch(q: Dictionary) -> void:
	var sp := span(q)
	var n := sp.y - sp.x
	var unit := RedlineKit.box(Vector3.ONE)
	var parts: Array = []
	var hang: Array = []
	var last := {}
	const RISE := 46.0
	var bays := 22
	for k in bays + 1:
		var i := sp.x + int(round(float(n) * k / bays))
		var u := float(k) / bays * 2.0 - 1.0
		var y := RISE * (1.0 - u * u) - 9.0
		var up := y + 4.6 - 1.6 * (1.0 - u * u)
		var here := {}
		for side: float in [-1.0, 1.0]:
			here[side] = [edge(i, side, 2.2, y), edge(i, side, 2.2, up)]
			if not last.is_empty():
				for e in 2:
					parts.append([unit, RedlineKit.beam(last[side][e], here[side][e], 1.0 if e == 0 else 0.8), STEEL, 0.0, 0.35])
				parts.append([unit, RedlineKit.beam(last[side][k % 2], here[side][1 - k % 2], 0.4), STEEL, 0.0, 0.35])
			parts.append([unit, RedlineKit.beam(here[side][0], here[side][1], 0.45), STEEL, 0.0, 0.35])
			if y > 2.0:
				hang.append([unit, RedlineKit.beam(edge(i, side, 1.4, -0.4), here[side][0], 0.14), Color(0.3, 0.3, 0.32, 0.5), 0.0, 0.5])
		if up > 12.0:
			parts.append([unit, RedlineKit.beam(here[-1.0][1], here[1.0][1], 0.55), STEEL, 0.0, 0.35])
			if not last.is_empty() and (last[1.0][1] as Vector3).y > path.positions[posmod(i, path.count())].y + 12.0:
				parts.append([unit, RedlineKit.beam(last[-1.0][1], here[1.0][1], 0.35), STEEL, 0.0, 0.35])
				parts.append([unit, RedlineKit.beam(last[1.0][1], here[-1.0][1], 0.35), STEEL, 0.0, 0.35])
		last = here
	add_mesh(RedlineKit.build(parts), null, "SteelArch", 0.0, true)
	add_mesh(RedlineKit.build(hang), null, "SteelHangers", 520.0)
	var strip := RedlineStrip.new()
	var con := Color(0.62, 0.55, 0.48, 1.0)
	var paint := Color(STEEL.r, STEEL.g, STEEL.b, 0.1)
	for side: float in [-1.0, 1.0]:
		strip.sweep(path, sp.x, sp.y, 4, side, t.wall_line, [[0.3, 0.34, con, 0.0], [1.6, 0.2, con, 0.0], [1.6, -0.5, paint, 0.0], [1.4, -2.2, paint, 0.0], [0.6, -2.3, paint, 0.0], [0.4, -0.9, con, 0.0], [-INF, -0.9, con, 0.0]])
	add_mesh(strip.commit(), strip_mat, "ArchDeck", 800.0, true)

# ------------------------------------------------------------------ the town

func _house(at: Transform3D, w: float, d: float, h: float, wall: Color, parts: Array, porch: bool) -> void:
	var trim := Color(0.24, 0.15, 0.1, 0.8)
	parts.append([RedlineKit.box(Vector3(w, h + 2.0, d)), at * RedlineKit.at(0, h * 0.5 - 1.0, 0), wall])
	parts.append([RedlineKit.box(Vector3(w + 0.5, 0.5, d + 0.5)), at * RedlineKit.at(0, h, 0), wall.darkened(0.25)])
	for k in int(w / 3.2):
		var x := (k + 0.5) * 3.2 - int(w / 3.2) * 1.6
		var door := k % 3 == 1
		parts.append([RedlineKit.box(Vector3(1.3, 2.2 if door else 1.3, 0.1)), at * RedlineKit.at(x, 1.1 if door else 1.75, -d * 0.5 - 0.03), Color(0.05, 0.08, 0.1, 0.1) if not door else trim, 0.0, 0.4 if not door else 0.0])
		parts.append([RedlineKit.box(Vector3(1.6, 0.14, 0.2)), at * RedlineKit.at(x, 2.5, -d * 0.5 - 0.06), trim])
	if porch:
		parts.append([RedlineKit.box(Vector3(w + 0.4, 0.16, 2.6)), at * RedlineKit.at(0, 3.0, -d * 0.5 - 1.3, Basis(Vector3.RIGHT, 0.1)), trim])
		for k in 5:
			parts.append([RedlineKit.box(Vector3(0.16, 3.0, 0.16)), at * RedlineKit.at((k / 4.0 - 0.5) * w, 1.4, -d * 0.5 - 2.4), trim])

func _town() -> void:
	const WALLS: Array[Color] = [Color(0.72, 0.5, 0.34, 0.95), Color(0.66, 0.36, 0.24, 0.95), Color(0.78, 0.66, 0.5, 0.95), Color(0.35, 0.5, 0.5, 0.9), Color(0.6, 0.3, 0.2, 0.95)]
	var sp := span(def.piece("town"))
	var groups: Array = []
	var parts: Array = []
	var i := sp.x + 10
	while i < sp.y - 10:
		for side: float in [-1.0, 1.0]:
			if side > 0.0 and (path.dists[posmod(i, path.count())] < 110.0 or path.dists[posmod(i, path.count())] > path.length - 110.0):
				continue  # the stands
			var w := rng.randf_range(10.0, 20.0)
			var d := rng.randf_range(8.0, 11.0)
			var p := edge(i, side, rng.randf_range(9.0, 14.0) + d * 0.5)
			if gap(p, 50.0) < d * 0.5 + 5.0 or _clash(p, w * 0.6):
				continue
			_taken.append(Vector3(p.x, p.z, w * 0.6))
			p.y = ground.at(p.x, p.z)
			var face := facing(i) * Basis(Vector3.UP, PI * 0.5 * side)  # the front looks at the road
			_house(Transform3D(face, p), w, d, rng.randf_range(4.0, 7.0), WALLS[rng.randi() % 5], parts, rng.randf() < 0.6)
		i += 11
		if parts.size() > 160:
			groups.append(parts)
			parts = []
	groups.append(parts)
	for k in groups.size():
		if not (groups[k] as Array).is_empty():
			add_mesh(RedlineKit.build(groups[k]), null, "Town%d" % k, 620.0, true)
	_fuel_stop(path.index_at(250.0), -1.0)
	_water_tower(path.index_at(path.length - 60.0), -1.0)
	_wires(sp)

## A filling station under a big canopy, right on the road.
func _fuel_stop(i: int, side: float) -> void:
	var p := edge(i, side, 13.0)
	p.y = maxf(ground.at(p.x, p.z), path.positions[i].y - 1.0)
	var xf := Transform3D(facing(i) * Basis(Vector3.UP, PI * 0.5 * side), p)
	var white := Color(0.88, 0.85, 0.8, 0.5)
	var red := Color(0.75, 0.08, 0.04, 0.4)
	var parts: Array = [[RedlineKit.box(Vector3(26, 0.9, 12)), RedlineKit.at(0, 5.6, 0), white], [RedlineKit.box(Vector3(26.2, 0.45, 12.2)), RedlineKit.at(0, 5.6, 0), red, 0.25],
		[RedlineKit.box(Vector3(27, 0.4, 13)), RedlineKit.at(0, -0.1, 0), Color(0.5, 0.45, 0.4, 0.95)]]
	for x: float in [-9.0, 0.0, 9.0]:
		parts.append([RedlineKit.box(Vector3(0.5, 5.4, 0.5)), RedlineKit.at(x, 2.7, 0), white])
		for z: float in [-2.2, 2.2]:
			parts.append([RedlineKit.box(Vector3(0.9, 1.7, 0.6)), RedlineKit.at(x, 0.95, z), red, 0.0, 0.2])
			parts.append([RedlineKit.box(Vector3(0.7, 0.5, 0.64)), RedlineKit.at(x, 1.35, z), Color(0.08, 0.1, 0.12, 0.2), 0.0, 0.4])
		parts.append([RedlineKit.box(Vector3(3.0, 0.06, 0.8)), RedlineKit.at(x, 5.1, 0), Color(1, 0.95, 0.85, 0.3), 1.2])
	parts.append([RedlineKit.box(Vector3(0.7, 15.0, 0.7)), RedlineKit.at(15.5, 7.0, -3), Color(0.3, 0.3, 0.32, 0.5), 0.0, 0.5])
	parts.append([RedlineKit.box(Vector3(5.4, 3.4, 0.6)), RedlineKit.at(15.5, 14.5, -3, Basis(Vector3.UP, PI * 0.5)), red, 0.3])
	parts.append([RedlineKit.box(Vector3(4.6, 0.8, 0.7)), RedlineKit.at(15.5, 15.2, -3, Basis(Vector3.UP, PI * 0.5)), white, 0.3])
	parts.append([RedlineKit.box(Vector3(3.6, 0.5, 0.7)), RedlineKit.at(15.5, 14.0, -3, Basis(Vector3.UP, PI * 0.5)), white, 0.3])
	add_mesh(RedlineKit.build(parts), null, "FuelStop", 620.0, true).transform = xf

func _water_tower(i: int, side: float) -> void:
	var p := edge(i, side, 30.0)
	p.y = ground.at(p.x, p.z)
	var steel := Color(0.4, 0.33, 0.28, 0.6)
	var parts: Array = [[RedlineKit.tube(5.0, 5.0, 7.0, 18), RedlineKit.at(0, 21.0, 0), Color(0.75, 0.7, 0.62, 0.6)], [RedlineKit.tube(5.3, 0.4, 3.0, 18), RedlineKit.at(0, 26.0, 0), Color(0.6, 0.12, 0.06, 0.6)],
		[RedlineKit.tube(6.0, 6.0, 0.3, 18), RedlineKit.at(0, 17.4, 0), steel]]
	for a in 4:
		var q := Vector3(cos(a * PI * 0.5 + 0.78), 0, sin(a * PI * 0.5 + 0.78))
		var r := Vector3(cos((a + 1) * PI * 0.5 + 0.78), 0, sin((a + 1) * PI * 0.5 + 0.78))
		parts.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(q * 6.5 - Vector3.UP * 2.0, q * 4.4 + Vector3.UP * 17.5, 0.4), steel])
		for y: float in [0.0, 8.5]:
			parts.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(q * lerpf(6.4, 5.4, y / 8.5) + Vector3.UP * y, r * lerpf(5.4, 4.5, y / 8.5) + Vector3.UP * (y + 8.5), 0.16), steel])
	add_mesh(RedlineKit.build(parts), null, "WaterTower", 0.0, true).position = p

## Telegraph poles and their sagging wires along the straight.
func _wires(sp: Vector2i) -> void:
	var wood := Color(0.26, 0.17, 0.11, 0.95)
	var pole := RedlineKit.build([[RedlineKit.tube(0.2, 0.14, 11.0, 6), RedlineKit.at(0, 4.5, 0), wood], [RedlineKit.box(Vector3(2.8, 0.18, 0.18)), RedlineKit.at(0, 9.2, 0), wood], [RedlineKit.box(Vector3(2.0, 0.16, 0.16)), RedlineKit.at(0, 8.3, 0), wood]])
	var xf: Array[Transform3D] = []
	var wires: Array = []
	var last := Vector3.INF
	var last_b := Basis()
	for i in range(sp.x, sp.y, 20):
		var p := edge(i, -1.0, 6.0)
		p.y = lerpf(path.positions[posmod(i, path.count())].y, ground.at(p.x, p.z), 0.5)
		var b := facing(i)
		xf.append(Transform3D(b, p))
		if last != Vector3.INF:
			for x: float in [-1.25, 1.25]:
				var from := last + last_b * Vector3(x, 9.35, 0)
				var to := p + b * Vector3(x, 9.35, 0)
				for k in 5:
					var u0 := k / 5.0
					var u1 := (k + 1) / 5.0
					wires.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(from.lerp(to, u0) - Vector3.UP * 4.4 * u0 * (1.0 - u0), from.lerp(to, u1) - Vector3.UP * 4.4 * u1 * (1.0 - u1), 0.045), Color(0.05, 0.05, 0.05, 0.8)])
		last = p
		last_b = b
	scatter("Poles", pole, xf, 520.0, [], [], false, true)
	add_mesh(RedlineKit.build(wires), null, "Wires", 520.0)

# ------------------------------------------------------------------ plants and stones

static func _saguaro(high: float, arms: Array) -> ArrayMesh:
	var green := Color(0.2, 0.3, 0.14, 0.9)
	var cap := ThemeKit.sphere(1.0, -1.0, 8)
	var parts: Array = [[RedlineKit.tube(0.32, 0.3, high, 8), RedlineKit.at(0, high * 0.5 - 0.3, 0), green], [cap, RedlineKit.at(0, high - 0.3, 0, Basis.from_scale(Vector3(0.3, 0.42, 0.3))), green]]
	for a: Array in arms:  # [height it leaves the trunk, length, side]
		var x: float = a[2]
		parts.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(0, a[0], 0), Vector3(x * 1.1, float(a[0]) + 0.25, 0), 0.36), green])
		parts.append([RedlineKit.tube(0.22, 0.2, a[1], 7), RedlineKit.at(x * 1.1, float(a[0]) + float(a[1]) * 0.5, 0), green])
		parts.append([cap, RedlineKit.at(x * 1.1, float(a[0]) + float(a[1]), 0, Basis.from_scale(Vector3(0.2, 0.3, 0.2))), green])
	return RedlineKit.build(parts)

func _boulder(seed_value: int) -> ArrayMesh:
	var m := ThemeKit.sphere(1.0, -1.0, 9)
	var a := RedlineKit.arrays_of(m)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in v:
		st.add_vertex(p * (1.0 + 0.55 * _relief.get_noise_3d(p.x * 22.0 + seed_value * 60.0, p.y * 22.0, p.z * 22.0)))
	for e in a[Mesh.ARRAY_INDEX] as PackedInt32Array:
		st.add_index(e)
	st.generate_normals()
	var out := st.commit()
	out.surface_set_material(0, ground_mat)
	return out

func _plants() -> void:
	tree_mat.set_shader_parameter("gain", 1.25)
	var cacti: Array = [[] as Array[Transform3D], [] as Array[Transform3D]]
	var stones: Array = [[] as Array[Transform3D], [] as Array[Transform3D], [] as Array[Transform3D]]
	for k in 5600:
		var near := k % 2 == 0
		var p: Vector3
		if near:
			p = edge(rng.randi() % path.count(), 1.0 if rng.randf() < 0.5 else -1.0, rng.randf_range(3.5, 48.0))
		else:
			p = from_plan(rng.randf_range(-640, 640), rng.randf_range(-600, 560))
		if gap(p, 24.0) < 3.0 or _clash(p, 1.0) or ground.normal(p.x, p.z).y < 0.84 or headroom_at(p) < 20.0:
			continue
		p.y = ground.at(p.x, p.z) - 0.12
		var pick := rng.randf()
		if pick < 0.13:
			cacti[k % 4 / 2].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.7, 1.25)), p))
		elif pick < 0.36:
			var b := rng.randf_range(0.35, 1.0) if near else rng.randf_range(0.8, 3.4)
			stones[k % 3].append(Transform3D(Basis.from_scale(Vector3(b * rng.randf_range(0.8, 1.5), b * rng.randf_range(0.55, 1.0), b)), p))
		else:
			tree("olive", p, rng.randf_range(0.22, 0.52), [Color(0.95, 0.95, 0.6), Color(0.8, 0.92, 0.62), Color(1.1, 0.95, 0.62)][k % 3], false)
	scatter("SaguaroA", _saguaro(6.0, [[2.4, 2.2, 1.0], [3.1, 1.5, -1.0]]), cacti[0], 480.0, [], [], true, true, 300.0)
	scatter("SaguaroB", _saguaro(4.4, [[1.8, 1.6, -1.0]]), cacti[1], 480.0, [], [], true, true, 300.0)
	for k in 3:
		scatter("Stones%d" % k, _boulder(k), stones[k], 420.0, [], [], true, false, 320.0)
	flush_trees(300.0, 2)

## Is this point under the bridge?
func headroom_at(p: Vector3) -> float:
	return 0.0 if plan(p).distance_to(_cross) < 60.0 else INF

func _stage() -> void:
	for s: float in [10.0, 50.0, -75.0]:
		grandstand(s, 1.0)
	flag_rows([[-90.0, 150.0, 10.0]], [Color(0.75, 0.08, 0.03), Color(0.95, 0.6, 0.08), Color(0.92, 0.88, 0.8), Color(0.05, 0.3, 0.42)])
	var fr := Color(0.3, 0.17, 0.11, 0.6)
	var at := 0
	for e: Array in [[330.0, 1], [620.0, 7], [1480.0, 4], [1960.0, 0], [2560.0, 6]]:
		board_over(e[0], e[1], at, fr, fr)
		at += 1

# ------------------------------------------------------------------ the horizon

func _far_off() -> void:
	_balloons([[-180.0, 120.0, 150.0, 0.02], [140.0, 200.0, 185.0, 0.1], [-360.0, -200.0, 205.0, 0.55], [350.0, -20.0, 170.0, 0.93], [40.0, -300.0, 225.0, 0.14]])
	var far := ground_mat.duplicate() as ShaderMaterial
	storm_mats.append(far)
	far.set_shader_parameter("rock_gain", 0.85)
	mountains(1050.0, 2500.0, 0.0, 360.0, -10.0, 210.0, 6, far, 0.35)
	mountains(2100.0, 3400.0, -110.0, 130.0, -20.0, 420.0, 17, far, 0.9)
	_turbines()
	_train()

func _turbines() -> void:
	var white := Color(0.88, 0.88, 0.88, 0.5)
	var blade: Array = [[ThemeKit.sphere(1.3, -1.0, 8), Transform3D(), white]]
	for k in 3:
		var b := Basis(Vector3.BACK, TAU * k / 3.0)
		blade.append([RedlineKit.tube(0.85, 0.18, 27.0, 5), Transform3D(b * Basis.from_scale(Vector3(1, 1, 0.3)), b * Vector3(0, 14.0, 0)), white])
	var rotor := RedlineKit.build(blade)
	var mast: Array[Transform3D] = []
	for k in 5:
		var p := from_plan(690.0 + 60.0 * (k % 2), -330.0 + k * 150.0)
		p.y = ground.at(p.x, p.z) - 2.0
		mast.append(Transform3D(Basis(), p))
		var r := add_mesh(rotor, null, "Rotor%d" % k)
		r.position = p + Vector3(-3.0, 58.0, 0)
		r.rotation = Vector3(0, PI * 0.5 - 0.3, k * 0.7)
		when_live(r, func() -> void: r.create_tween().set_loops().tween_property(r, "rotation:z", TAU, 5.5 + k * 0.4).as_relative())
	scatter("Masts", RedlineKit.build([[RedlineKit.tube(1.7, 1.0, 60.0, 10), RedlineKit.at(0, 30.0, 0), white]]), mast, 0.0, [], [], false, true)

## A goods train crossing the plain on a timber trestle, south of the town.
func _train() -> void:
	const Z := 540.0
	const DECK := 9.0
	var wood := Color(0.25, 0.15, 0.09, 0.95)
	var bent := RedlineKit.build([[RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(0, -14, -4.5), Vector3(0, 0, -1.6), 0.5), wood], [RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(0, -14, 4.5), Vector3(0, 0, 1.6), 0.5), wood],
		[RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(0, -9, -3.4), Vector3(0, -2, 2.0), 0.3), wood], [RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(0, -9, 3.4), Vector3(0, -2, -2.0), 0.3), wood],
		[RedlineKit.box(Vector3(12.2, 0.8, 4.0)), RedlineKit.at(0, 0.4, 0), wood], [RedlineKit.box(Vector3(12.2, 0.2, 0.2)), RedlineKit.at(0, 0.9, -0.9), Color(0.4, 0.38, 0.36, 0.4), 0.0, 0.8], [RedlineKit.box(Vector3(12.2, 0.2, 0.2)), RedlineKit.at(0, 0.9, 0.9), Color(0.4, 0.38, 0.36, 0.4), 0.0, 0.8]])
	var xf: Array[Transform3D] = []
	var y := FLOOR_Y + DECK
	for x in range(-820, 830, 12):
		xf.append(Transform3D(Basis(), from_plan(x, Z, y)))
	scatter("Trestle", bent, xf, 0.0)
	var cars: Array = []
	var hues: Array[Color] = [Color(0.5, 0.1, 0.05, 0.6), Color(0.12, 0.25, 0.35, 0.6), Color(0.7, 0.4, 0.08, 0.6), Color(0.35, 0.36, 0.36, 0.6)]
	for k in 17:
		var x := -k * 15.0
		if k < 2:
			cars.append([RedlineKit.box(Vector3(14.0, 3.6, 2.9)), RedlineKit.at(x, 3.2, 0), Color(0.72, 0.3, 0.05, 0.4), 0.0, 0.2])
			cars.append([RedlineKit.box(Vector3(3.4, 1.3, 3.0)), RedlineKit.at(x + 4.0, 5.4, 0), Color(0.08, 0.08, 0.09, 0.4)])
			cars.append([RedlineKit.box(Vector3(0.1, 0.5, 1.6)), RedlineKit.at(x + 7.05, 4.2, 0), Color(1, 0.95, 0.8, 0.3), 4.0])
		else:
			cars.append([RedlineKit.box(Vector3(13.0, 2.7 if k % 5 != 0 else 5.4, 2.6)), RedlineKit.at(x, 3.0 if k % 5 != 0 else 4.3, 0), hues[k % 4]])
		cars.append([RedlineKit.box(Vector3(13.6, 0.5, 2.4)), RedlineKit.at(x, 1.35, 0), Color(0.07, 0.07, 0.08, 0.7)])
	var train := add_mesh(RedlineKit.build(cars), null, "Train")
	var a := from_plan(-820.0, Z, y + 0.4)
	var b := from_plan(1060.0, Z, y + 0.4)
	when_live(train, func() -> void: train.create_tween().set_loops().tween_property(train, "position", b, 110.0).from(a))
