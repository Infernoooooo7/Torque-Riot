class_name RedlineOpenWorld
extends RedlineWorld
## What the REDLINE circuits through open country share: ground fitted to the road, verges, tree cards
## with their shadows baked onto the road, galleries cut into a cliff, stone viaducts and far mountains.

const TREES := "res://assets/textures/redline/trees.png"
## Tree cards in the atlas: [u, v, width, height (0..1), metres high, share of the picture shown from the
## top (the bare trunk stays underground), metres wide].
const CARDS := {
	"fir_a": [0.0, 0.0, 0.25, 1.0, 19.14, 0.76, 9.57],
	"fir_b": [0.25, 0.0, 0.25, 1.0, 14.22, 0.76, 7.11],
	"cypress_a": [0.75, 0.0, 0.125, 1.0, 19.14, 0.68, 4.78],
	"cypress_b": [0.875, 0.25, 0.125, 0.75, 14.22, 0.72, 4.74],
	"olive": [0.5, 0.0, 0.25, 0.5, 4.28, 0.99, 4.28],
	"pine": [0.5, 0.5, 0.25, 0.5, 15.03, 0.86, 15.03],
	"cherry": [0.0, 0.0, 1.0, 1.0, 8.5, 1.0, 8.5],  # its own picture: cherry.png
}
const VERGE: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.17, 0.03), Vector2(0.52, 0.5), Vector2(1.0, 1.0)]  ## (share of the way out, share of the way down to the ground)
const GRASS_ROWS: Array[float] = [1.3, 2.9, 4.7, 6.8, 9.4, 12.6]  ## m from the barrier
const GRASS_CLEAR := 0.6  ## m from the barrier to the nearest blade
const GRASS_STEP := 2.3  ## m between two clumps along the road
const GRASS_FAR := 135.0  ## m (blades have shrunk to nothing before that, a square is drawn whole)
const GRASS_CELL := 110.0
const BLADES := 84
const CLUMP := Vector2(2.6, 2.2)  ## m
const TUBE := 7.0  ## m: gallery ceiling over the road
const BAY := 9.0  ## m between gallery pillars
const PIER_X := Vector2(0.05, 1.0)  ## m outside the wall line
const PIER_SHADE := Color(0.62, 0.52, 0.42)  ## no sky reaches the side under the vault: dimmer, and warm from the lamps
const PIER: Array[Vector2] = [Vector2(0.75, 0.7), Vector2(0.75, 3.3), Vector2(0.92, 3.36), Vector2(0.92, 3.6), Vector2(0.78, 3.66), Vector2(0.92, 4.05),
	Vector2(1.25, 4.45), Vector2(1.8, 4.82), Vector2(2.6, 5.08), Vector2(3.6, 5.2), Vector2(3.6, 5.3)]  ## (half width, height): shaft, moulding, arch

var ground: RedlineTerrain
var ground_mat: ShaderMaterial
var tree_mat: ShaderMaterial
var to_sun: Vector3
var peak_rings: int = 25  ## detail of one slice of mountains()
var peak_steps: int = 48
var _verge: Callable  ## how wide the verge is: (sample, side) -> m
var _tree_xf: Dictionary = {}  ## card -> Array[Transform3D]
var _tree_col: Dictionary = {}

## Storm clouds take the sunbeams and most of the baked sunlight in the galleries with them.
func on_storm(on: bool) -> void:
	for m: ShaderMaterial in [road_mat, strip_mat]:
		m.set_shader_parameter("lamp_gain", look.lamp_gain * (0.4 if on and not look.night else 1.0))
	for h in _halos:
		h.visible = (look.night or not on) and (GraphicsSettings.current == null or GraphicsSettings.current.light_cones)

const BANK_STEP := 86.0  ## m along the road from one try to the next
const BANK_OUT := Vector2(75.0, 260.0)  ## m from the road

## Height of open water at a place (-INF: none).
func water_at(_x: float, _z: float) -> float:
	return -INF

## Banks of mist at the foot of the slopes and over water, and a sheet of it on low ground.
func _banks() -> void:
	var v := Mist.values()
	var sheet := ground.low_mist(path, water_at, v.low_deep)
	if sheet != null:
		mist.append(add_mesh(sheet, Mist.low_material(look), "MistLow"))
	var xf: Array[Transform3D] = []
	var s := 0.0
	while s < path.length:
		var i := path.index_at(s)
		for side: float in [-1.0, 1.0]:
			var p := edge(i, side, rng.randf_range(BANK_OUT.x, BANK_OUT.y))
			var g := ground.at(p.x, p.z)
			var water := water_at(p.x, p.z)
			if gap(p, 90.0) < BANK_CLEAR or g > water and ground.normal(p.x, p.z).y < 0.86 or g > path.positions[i].y + 14.0:
				continue
			var size := v.size_from.lerp(v.size_to, rng.randf())
			xf.append(Mist.place(Vector3(p.x, maxf(g, water) - 0.5, p.z), size))
		s += BANK_STEP
	if not xf.is_empty():
		mist.append_array(spread("MistBank", Mist.card(Mist.bank_material(look, look.mist)), xf, 0.0))  # one draw for all of them

func plan(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) + def.plan_origin

func from_plan(x: float, z: float, y: float = 0.0) -> Vector3:
	return Vector3(x - def.plan_origin.x, y, z - def.plan_origin.y)

func open_country(size: Vector2, cell: float, shape: Callable, rule: Callable) -> void:
	to_sun = t._moon.basis.z.normalized()
	ground = RedlineTerrain.new(-size * 0.5, size, cell, shape)
	ground.fit(path, t.wall_line, rule)
	storm_mats.append(ground_mat)
	tree_mat = shader("tree", {"atlas": load(TREES), "noise_tex": SurfaceValues.NOISE})

const VERGE_STEP := 3  ## samples from one row of the verge's mesh to the next

## Strips of ground from the barrier down to the terrain, so the road's edge is never a knife.
## `kind`: Callable(sample, side) -> metres wide (0 = none: bridges, open galleries).
func verges(width: Callable) -> void:
	_verge = width
	var n := path.count()
	const STEP := VERGE_STEP
	for from in range(0, n, CHUNK):
		var v := PackedVector3Array()
		var nn := PackedVector3Array()
		var idx := PackedInt32Array()
		var to := mini(from + CHUNK, n)
		for side: float in [-1.0, 1.0]:
			for i in range(from, to, STEP):
				var j := mini(i + STEP, to)
				var wa: float = width.call(posmod(i, n), side)
				var wb: float = width.call(posmod(j, n), side)
				if wa <= 0.0 or wb <= 0.0:
					continue
				var a := v.size()
				for e: Array in [[i, wa], [j, wb]]:
					var wide: float = e[1]
					var far_p := edge(e[0], side, wide)
					var g := ground.at(far_p.x, far_p.z) - 0.7
					var foot := edge(e[0], side, 0.3).y - 0.04
					var nrm := (Vector3.UP * 0.6 + ground.normal(far_p.x, far_p.z)).normalized()
					for m in VERGE:
						var q := edge(e[0], side, 0.3 + (wide - 0.3) * m.x)
						q.y = lerpf(foot - m.x * 0.5, g, m.y)
						v.append(q)
						nn.append(Vector3.UP.lerp(nrm, m.y).normalized())
				for q in 3:
					if side > 0.0:
						idx.append_array([a + q, a + q + 4, a + q + 1, a + q + 1, a + q + 4, a + q + 5])
					else:
						idx.append_array([a + q, a + q + 1, a + q + 4, a + q + 1, a + q + 5, a + q + 4])
		if idx.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		add_mesh(m, ground_mat, "Verge%d" % (from / CHUNK), 520.0)

# ------------------------------------------------------------------ grass

## The ground `out` m from the barrier: the verge's own slope, then the terrain.
func beside(i: int, side: float, out: float, wide: float = -1.0) -> Vector3:
	var p := edge(i, side, out)
	if wide < 0.0:
		wide = _verge.call(posmod(i, path.count()), side)
	if out >= wide:
		p.y = ground.at(p.x, p.z)
		return p
	var far_p := edge(i, side, wide)
	var g := ground.at(far_p.x, far_p.z) - 0.7
	var foot := edge(i, side, 0.3).y - 0.04
	var x := (out - 0.3) / (wide - 0.3)
	for k in range(1, VERGE.size()):
		if x <= VERGE[k].x:
			var a := lerpf(foot - VERGE[k - 1].x * 0.5, g, VERGE[k - 1].y)
			var b := lerpf(foot - VERGE[k].x * 0.5, g, VERGE[k].y)
			p.y = maxf(lerpf(a, b, inverse_lerp(VERGE[k - 1].x, VERGE[k].x, x)), ground.at(p.x, p.z) if x > 0.9 else -INF)
			break
	return p

## The same, as the verge's mesh draws it: straight from row to row, so under a crest it lies lower.
func drawn(i: int, side: float, out: float, wide: float) -> Vector3:
	var p := beside(i, side, out)
	var part := i % CHUNK % VERGE_STEP
	if part == 0 or out >= wide:
		return p
	var straight := lerpf(beside(i - part, side, out).y, beside(i - part + VERGE_STEP, side, out).y, float(part) / VERGE_STEP)
	p.y = maxf(minf(p.y, straight), ground.at(p.x, p.z))
	return p

func finished() -> void:
	_verge = Callable()  # it holds on to this world, which then would never go

var water_line: float = -INF  ## m: a lake or the sea stands this high

var _shoulder: PackedFloat32Array = []  ## by sample and side: m of verge, 0 = nothing can stand there, -1 = not looked yet

func stand_on(s: float, side: float, out: float) -> Vector3:
	var i := path.index_at(s)
	if _shoulder.is_empty():
		_shoulder.resize(path.count() * 2)
		_shoulder.fill(-1.0)
	var k := i * 2 + (1 if side > 0.0 else 0)
	if _shoulder[k] < 0.0:
		_shoulder[k] = _verge_there(i, side)
	var wide := _shoulder[k]
	if wide <= 0.0:
		return Vector3.INF
	var p := (edge(i, side, out) if out >= wide else beside(i, side, out, wide)) + path.dirs[i] * (s - path.dists[i])
	p.y = ground.at(p.x, p.z) if out >= wide else maxf(p.y, ground.at(p.x, p.z))
	return p if p.y > water_line else Vector3.INF

## 0 on a bridge, under a rock face or a roof, and close to one.
func _verge_there(i: int, side: float) -> float:
	if not _verge.is_valid() or under_roof(i):
		return 0.0
	var n := path.count()
	var wide: float = _verge.call(i, side)
	return wide if float(_verge.call(posmod(i + MOUTH, n), side)) == wide and float(_verge.call(posmod(i - MOUTH, n), side)) == wide else 0.0

## Real blades on both sides of the road, `high` m tall. `thick` = share of the places that have some,
## `ok`: Callable(place) -> bool, `tip`: colour of the tips against the ground's.
func grass(high: float, thick: float, tip: Color, ok: Callable = Callable()) -> void:
	var mat := shader("grass", {"noise_tex": SurfaceValues.NOISE, "tip": tip})
	for k: String in ["ground_tex", "ground_a", "ground_b", "ground_gain"]:
		mat.set_shader_parameter(k, ground_mat.get_shader_parameter(k))
	storm_mats.append(mat)
	var mesh := clump(rng)
	mesh.surface_set_material(0, mat)
	var xf: Array[Transform3D] = []
	var s := 0.0
	while s < path.length:
		var i := path.index_at(s)
		s += GRASS_STEP
		for side: float in [-1.0, 1.0]:
			var wide: float = _verge.call(i, side)
			if wide <= 0.0 or [-6, 6].any(func(o: int) -> bool: return float(_verge.call(posmod(i + o, path.count()), side)) != wide):  # it ends hereabouts
				continue
			for row in GRASS_ROWS:
				if rng.randf() > thick:
					continue
				var out := maxf(row + rng.randf_range(-0.4, 0.6), GRASS_CLEAR + CLUMP.x * 0.5)
				var p := beside(i, side, out)
				var along := beside(i + 2, side, out) - p
				var across := beside(i, side, out + 1.0) - p
				var up := along.cross(across).normalized()
				up *= signf(up.y)
				if up.y < 0.78 or gap(p, 20.0) < GRASS_CLEAR + CLUMP.x * 0.5 - 0.1 or (ok.is_valid() and not ok.call(p)):
					continue
				p = drawn(i, side, out, wide)
				var x := across.normalized()
				xf.append(Transform3D(Basis(x, up, x.cross(up)) * Basis(Vector3.UP, PI * rng.randi_range(0, 1))
					* Basis.from_scale(Vector3(1.0, high * rng.randf_range(0.7, 1.25), 1.0)), p - Vector3.UP * 0.05))
	scatter("Grass", mesh, xf, GRASS_FAR, [], [], true, false, GRASS_CELL)
	for n in root.find_children("Grass_*", "MultiMeshInstance3D", true, false):
		_grass.append(n)

## A patch of blades, 1 m tall; each is one triangle.
static func clump(rng: RandomNumberGenerator) -> ArrayMesh:
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	for k in BLADES:
		var at := Vector3(rng.randf_range(-0.5, 0.5) * CLUMP.x, 0.0, rng.randf_range(-0.5, 0.5) * CLUMP.y)
		var way := Vector3.RIGHT.rotated(Vector3.UP, rng.randf_range(-0.9, 0.9))
		var lean := Vector3(rng.randf_range(-0.22, 0.22), rng.randf_range(0.55, 1.0), rng.randf_range(-0.22, 0.22))
		var own := Color(rng.randf(), 0.0, 0.0)
		for c: Array in [[at, -1.0, 0.0], [at + lean, 0.0, 1.0], [at, 1.0, 0.0]]:
			v.append(c[0])
			nn.append(way)
			uv.append(Vector2(c[1], c[2]))
			col.append(own)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = col
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-CLUMP.x, -0.1, -CLUMP.y), Vector3(CLUMP.x * 2.0, 1.2, CLUMP.y * 2.0))
	return m

# ------------------------------------------------------------------ trees

func tree(card: String, p: Vector3, scale: float, tint: Color = Color.WHITE, shade: bool = true) -> void:
	if not _tree_xf.has(card):
		_tree_xf[card] = [] as Array[Transform3D]
		_tree_col[card] = PackedColorArray()
	_tree_xf[card].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(scale * rng.randf_range(0.9, 1.15), scale, scale * rng.randf_range(0.9, 1.15))), p))
	var k := rng.randf_range(0.78, 1.18)
	var cols: PackedColorArray = _tree_col[card]
	cols.append(Color(tint.r * k * rng.randf_range(0.94, 1.08), tint.g * k, tint.b * k))
	_tree_col[card] = cols
	if shade and look.sun_energy > 0.5:
		var c: Array = CARDS[card]
		cast_shade(p, float(c[4]) * float(c[5]) * scale, float(c[6]) * scale * 0.32)

## Paint the shadow something `high` m tall and `wide` m across throws on the road (and only the road).
func cast_shade(p: Vector3, high: float, wide: float) -> void:
	var flat := Vector3(-to_sun.x, 0, -to_sun.z)
	var reach := high / maxf(0.12, tan(asin(to_sun.y)))
	flat = flat.normalized()
	if gap(p, 60.0) > minf(reach, 58.0):
		return
	var steps := clampi(int(reach / 5.0), 2, 12)
	for k in range(1, steps + 1):
		var q := p + flat * reach * (float(k) - 0.4) / steps
		var i := near_sample(q)
		if i < 0:
			continue
		var lat := path.lateral(q, i)
		if absf(lat) < t.wall_line(i) + wide:
			light.dim(path.dists[i], 0.5 + 0.5 * lat / t.wall_line(i), maxf(wide, 2.6), maxf(wide, 2.2) / (t.wall_line(i) * 2.0), 0.45 * rng.randf_range(0.6, 1.0))

func near_sample(p: Vector3) -> int:
	var best := -1
	var best_d := 900.0
	var cx := floori(p.x / NEAR_CELL)
	var cz := floori(p.z / NEAR_CELL)
	for x in range(cx - 1, cx + 2):
		for z in range(cz - 1, cz + 2):
			for i: int in _near.get(Vector2i(x, z), PackedInt32Array()):
				var d := Vector2(path.positions[i].x - p.x, path.positions[i].z - p.z).length_squared()
				if d < best_d:
					best_d = d
					best = i
	return best

static func card_mesh(card: String, quads: int) -> ArrayMesh:
	var c: Array = CARDS[card]
	var high := float(c[4]) * float(c[5])
	var half := float(c[6]) * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in quads:
		var d := Vector3.RIGHT.rotated(Vector3.UP, PI * k / quads)
		var flip := k % 2 == 1
		for q: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			var u := (q.x if not flip else -q.x) * 0.5 + 0.5
			st.set_uv(Vector2(float(c[0]) + clampf(u, 0.01, 0.99) * float(c[2]), float(c[1]) + float(c[3]) * float(c[5]) * (1.0 - q.y) + 0.002))
			st.add_vertex(d * q.x * half + Vector3.UP * (q.y * high - 0.15))
	st.generate_normals()
	return st.commit()

## One tree for every card of trees.png: a 1 x 1 x 1 m cross. The tree's transform makes it as big as its card, its
## custom data says where on the picture that card is, so a whole wood of all kinds is one draw (`joined` in the shader).
static func any_tree(quads: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in quads:
		var d := Vector3.RIGHT.rotated(Vector3.UP, PI * k / quads)
		var flip := k % 2 == 1
		for q: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			st.set_uv(Vector2(clampf((q.x if not flip else -q.x) * 0.5 + 0.5, 0.01, 0.99), 1.0 - q.y))
			st.set_normal(Vector3.UP)
			st.add_vertex(d * q.x * 0.5 + Vector3.UP * (q.y - UNIT_FOOT))
	return st.commit()

const UNIT_FOOT := 0.01  ## of its height below the origin: the shader takes what is under the origin for the trunk's foot

## `own`: card -> shader settings that differ from the other trees'.
func flush_trees(far: float, quads: int = 3, own: Dictionary = {}) -> void:
	var xf: Array[Transform3D] = []
	var col := PackedColorArray()
	var at := PackedColorArray()
	var names := PackedStringArray()
	for card: String in _tree_xf:
		if own.has(card):
			var m := card_mesh(card, quads)
			var mat: ShaderMaterial = tree_mat.duplicate()
			for k: String in own[card]:
				mat.set_shader_parameter(k, own[card][k])
			storm_mats.append(mat)
			m.surface_set_material(0, mat)
			var mine: Array[Transform3D] = _tree_xf[card]
			scatter("Trees_" + card, m, mine, far, _tree_col[card], [], true)
			continue
		names.append(card)
		var c: Array = CARDS[card]
		var size := Vector3(float(c[6]), float(c[4]) * float(c[5]), float(c[6]))
		var part := Color(float(c[0]), float(c[1]) + 0.002, float(c[2]), float(c[3]) * float(c[5]))
		for one: Transform3D in _tree_xf[card]:
			xf.append(Transform3D(one.basis * Basis.from_scale(size), one.origin + one.basis.y * (UNIT_FOOT * size.y - 0.15)))
			at.append(part)
		col.append_array(_tree_col[card])
	if xf.is_empty():
		return
	names.sort()
	var wood := any_tree(quads)
	var joined: ShaderMaterial = tree_mat.duplicate()
	joined.set_shader_parameter("joined", true)
	storm_mats.append(joined)
	wood.surface_set_material(0, joined)
	scatter("Trees_" + "_".join(names), wood, xf, far, col, at, true)

# ------------------------------------------------------------------ galleries

## A gallery cut into the hillside: rock and vault on one side, an arcade open to the view (and the sun)
## on the other. `skin` colours the vault, `rock_roof` lays ground over it.
func gallery(q: Dictionary, skin: Color, light_col: Color, lamps: Color) -> void:
	light_col = sunlight(light_col)
	var sp := span(q)
	var open := float(q.get("open_side", -1))
	var con := Color(skin.r, skin.g, skin.b, 1.0)
	var dark := con.darkened(0.45)
	var a := sp.x
	while a < sp.y:
		var b := mini(a + CHUNK, sp.y)
		var s := RedlineStrip.new()
		s.sweep(path, a, b, 4, -open, t.wall_line, [[0.0, 0.0, dark, 0.0], [0.03, 1.0, dark, 0.0], [0.12, 1.05, con, 0.0], [0.1, 3.8, con, 0.0],
			[-0.5, 5.3, con, 0.0], [-1.9, 6.4, con, 0.0], [-4.4, TUBE, con, 0.0], [-INF, TUBE + 0.15, con, 0.0]])
		s.sweep(path, a, b, 4, open, t.wall_line, [[0.0, 0.0, dark, 0.0], [0.03, 0.75, con, 0.0], [1.1, 0.75, con, 0.0], [], [1.1, 5.25, con, 0.0], [0.0, 5.25, con, 0.0], [-0.5, 5.6, con, 0.0], [-1.9, 6.5, con, 0.0],
			[-4.4, TUBE, con, 0.0], [-INF, TUBE + 0.15, con, 0.0]])
		# the lintel and roof edge seen from outside
		s.sweep(path, a, b, 4, open, t.wall_line, [[-1.5, TUBE + 1.5, con, 0.0], [1.7, TUBE + 1.2, con, 0.0], [1.7, TUBE + 0.7, dark, 0.0], [1.1, TUBE + 0.6, con, 0.0], [1.1, 5.25, con, 0.0]], false)
		add_mesh(s.commit(), strip_mat, "Gallery%d" % a, 520.0, true)
		a = b
	_gallery_roof(sp, open)
	var pillar := RedlineKit.build([[pier_arrays(open), Transform3D(), dark.lightened(0.25)],
		[pier_arrays(open, true), Transform3D(), dark * PIER_SHADE]], stone_mat)
	var from := float(q["from"])
	var to := float(q["to"])
	light.shade(from, to, 0.16, 7.0)
	var xf: Array[Transform3D] = []
	var shafts: Array[Transform3D] = []
	var lamp_xf: Array[Transform3D] = []
	var k := 0
	var s1 := from + 1.0
	while s1 < to:
		var i := path.index_at(s1)
		xf.append(Transform3D(facing(i), edge(i, open)))
		var mid := path.index_at(s1 + BAY * 0.5)
		var sunny := not look.night and to_sun.dot(path.right_at(mid) * open) > 0.12
		if not sunny:  # a shaded arcade is lit by the sky and the snow outside
			light.pool(s1 + BAY * 0.5, 0.5 + open * 0.55, 9.0, 1.5, light_col * 2.0)
			light.pool(s1 + BAY * 0.5, 0.5 + open * 0.5, 4.0, 0.5, light_col * 1.6)
		if sunny and s1 + BAY < to:
			# where the low sun lands: a bright patch thrown across the road from every arch
			var side := path.right_at(mid) * open
			var along := to_sun.dot(path.dirs[mid]) / maxf(0.15, to_sun.dot(side))
			for m in 6:
				var x := 1.0 - m * 0.4
				light.pool(s1 + BAY * 0.5 - along * m * 3.4, 0.5 + open * 0.5 * x, 3.9, 0.3, light_col * (2.6 - m * 0.3))
			var win := edge(mid, open, 0.4, 5.0)
			shafts.append(Transform3D(Basis(path.dirs[mid] * (BAY - 2.6), Vector3.UP * 3.9, -to_sun * 17.0), win - Vector3.UP * 2.2))
		light.mirror(open, s1 + 1.0, s1 + BAY - 1.0, 1.0, 4.8, light_col * 1.1)
		if k % 2 == 0:
			lamp_xf.append(Transform3D(facing(i), path.positions[i] + Vector3.UP * (TUBE - 0.12)))
			light.pool(s1, 0.5, 7.0, 0.8, lamps * 0.45 * (GALLERY_NIGHT if look.night else 1.0))
		light.pool(s1, 0.5, 12.0, 1.4, light_col * 0.16)  # what the sunlit floor throws back
		s1 += BAY
		k += 1
	scatter("GalleryPillars", pillar, xf, 420.0, [], [], false, true, 160.0)
	scatter("GalleryLamps", RedlineKit.build([[RedlineKit.box(Vector3(2.4, 0.1, 0.3)), Transform3D(), RedlineKit.rough(lamps, 0.4), 3.0]]), lamp_xf, 300.0)
	if not shafts.is_empty():
		var beam := shader("shaft", {"tint": light_col})
		var quad := shaft_mesh()
		quad.surface_set_material(0, beam)
		var before := root.get_child_count()
		scatter("SunShafts", quad, shafts, 170.0, [], [], false, false, 120.0)
		for c in range(before, root.get_child_count()):
			_halos.append(root.get_child(c))
	for e: int in [sp.x, sp.y]:
		_portal(posmod(e, path.count()), open, con, 1.0 if e == sp.x else -1.0)

## A pier of the arcade in one piece, foot on the parapet, its head spreading into the two arches beside it.
## Faces outwards on either side of the road (`open` -1 left, 1 right). `to_road`: only the face the vault shades,
## else all the others.
static func pier_arrays(open: float, to_road: bool = false) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var face := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
		var base := v.size()
		var normal := (c - a).cross(b - a).normalized()
		var turned := normal.dot(out) < 0.0
		v.append_array([a, b, c, d])
		for _k in 4:
			n.append(-normal if turned else normal)
		idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2] if turned else [base, base + 1, base + 2, base, base + 2, base + 3])
	var x0 := PIER_X.x * open
	var x1 := PIER_X.y * open
	for k in PIER.size() - 1:
		var lo := PIER[k]
		var hi := PIER[k + 1]
		if lo.y < hi.y:
			for x: float in ([x0] if to_road else [x1]):
				face.call(Vector3(x, lo.y, -lo.x), Vector3(x, lo.y, lo.x), Vector3(x, hi.y, hi.x), Vector3(x, hi.y, -hi.x), Vector3.RIGHT * open * (1.0 if x == x1 else -1.0))
		if to_road:
			continue
		for z: float in [-1.0, 1.0]:
			var out := Vector3(0.0, lo.x - hi.x, z * (hi.y - lo.y))
			face.call(Vector3(x0, lo.y, z * lo.x), Vector3(x1, lo.y, z * lo.x), Vector3(x1, hi.y, z * hi.x), Vector3(x0, hi.y, z * hi.x), out)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = idx
	return arr

## Ground laid over the vault, from the lintel up to the hillside.
func _gallery_roof(sp: Vector2i, open: float) -> void:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	var rows := 7
	var i := sp.x
	var count := 0
	while true:
		var k := mini(i, sp.y)
		for r in rows:
			var u := float(r) / (rows - 1)
			var out := lerpf(1.2, -2.0 * t.wall_line(posmod(k, path.count())) - 17.0, u)
			var p := edge(k, open, out)
			var hill := ground.at(p.x, p.z)
			p.y = path.positions[posmod(k, path.count())].y + TUBE + 1.35 + 0.25 * sin(k * 0.35 + r * 2.0) * minf(u * 4.0, 1.0) + u * 1.2
			if r == rows - 1:
				p.y = hill - 1.0
			elif r == rows - 2:
				p.y = maxf(p.y, lerpf(p.y, hill, 0.6))
			v.append(p)
		count += 1
		if k >= sp.y:
			break
		i += 6
	for c in count - 1:
		for r in rows - 1:
			var a := c * rows + r
			if open < 0.0:
				idx.append_array([a, a + rows, a + 1, a + 1, a + rows, a + rows + 1])
			else:
				idx.append_array([a, a + 1, a + rows, a + 1, a + rows + 1, a + rows])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in v:
		st.add_vertex(p)
	for e in idx:
		st.add_index(e)
	st.generate_normals()
	add_mesh(st.commit(), ground_mat, "GalleryRoof%d" % sp.x, 700.0, true)

func _portal(i: int, open: float, con: Color, _dir: float) -> void:
	var w := t.wall_line(i)
	var c := RedlineKit.rough(con, 0.9)
	var parts: Array = [
		[RedlineKit.box(Vector3(26.0, 17.0, 2.4)), RedlineKit.at(-open * (w + 12.9), 4.5, 0), c],
		[RedlineKit.box(Vector3(3.0, 11.0, 2.4)), RedlineKit.at(open * (w + 1.4), 3.4, 0), c],
		[RedlineKit.box(Vector3(w * 2.0 + 6.4, 3.0, 2.6)), RedlineKit.at(0, TUBE + 1.3, 0), c.lightened(0.08)],
		[RedlineKit.box(Vector3(w * 2.0 + 7.4, 0.6, 3.2)), RedlineKit.at(0, TUBE + 2.9, 0), c.lightened(0.15)]]
	for x: float in [-1.0, 1.0]:
		parts.append([RedlineKit.box(Vector3(4.2, 1.6, 2.4)), RedlineKit.at(x * (w - 0.9), TUBE - 0.75, 0, Basis(Vector3.BACK, -x * 0.7)), c])
	var mi := add_mesh(RedlineKit.build(parts, stone_mat), null, "Portal%d" % i, 700.0, true)
	mi.transform = Transform3D(facing(i), path.positions[i])

# ------------------------------------------------------------------ viaducts

## Stone arches carrying the road over whatever is below.
func viaduct(q: Dictionary, stone: Color, bay: float, rise: float) -> void:
	var sp := span(q)
	var from := float(q["from"])
	var n := int(round(fposmod(float(q["to"]) - from, path.length) / bay))
	var len := fposmod(float(q["to"]) - from, path.length) / n
	var arches: Array[Transform3D] = []
	var piers: Array[Transform3D] = []
	for k in n + 1:
		var s := from + k * len
		var i := path.index_at(s)
		var p := path.positions[i]
		var g := ground.at(p.x, p.z) - 6.0
		piers.append(Transform3D(facing(i) * Basis.from_scale(Vector3(t.wall_line(i) + 0.6, p.y - 1.0 - g, 1)), Vector3(p.x, g, p.z)))
		if k < n:
			var m := path.pos_at(s + len * 0.5)
			var d := (path.pos_at(s + len) - p).normalized()
			var b := Basis.looking_at(d, Vector3.UP)
			arches.append(Transform3D(b * Basis.from_scale(Vector3(t.wall_line(i) + 0.55, 1, len)), (p + path.pos_at(s + len)) * 0.5 + Vector3.UP * (m.y - (p.y + path.pos_at(s + len).y) * 0.5)))
	var c := RedlineKit.rough(stone, 0.95)
	scatter("ViaductPiers", RedlineKit.build([[RedlineKit.box(Vector3(2.0, 1.0, 3.6)), RedlineKit.at(0, 0.5, 0), c], [RedlineKit.box(Vector3(2.12, 0.016, 4.4)), RedlineKit.at(0, 0.99 - rise / 60.0, 0), c.lightened(0.12)]], stone_mat), piers, 0.0, [], [], false, true)
	scatter("ViaductArches", _arch_mesh(rise, c, stone_mat), arches, 0.0, [], [], false, true)
	var strip := RedlineStrip.new()
	for side: float in [-1.0, 1.0]:
		strip.sweep(path, sp.x, sp.y, 4, side, t.wall_line, [[0.4, 0.2, stone, 0.0], [0.95, 0.2, stone, 0.0], [0.95, -0.7, stone, 0.0], [0.5, -0.95, stone, 0.0]])
	add_mesh(strip.commit(), strip_mat, "ViaductEdge", 700.0)

## One span, unit wide (x -1..1) and long (z -0.5..0.5): two faces and the curved underside.
static func _arch_mesh(rise: float, c: Color, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 14
	var top := -0.8
	for k in N:
		var z0 := float(k) / N - 0.5
		var z1 := float(k + 1) / N - 0.5
		var y0 := -2.0 - rise * (1.0 - sqrt(maxf(0.0, 1.0 - pow(z0 * 2.0 / 0.88, 2.0))) if absf(z0) < 0.44 else 1.0)
		var y1 := -2.0 - rise * (1.0 - sqrt(maxf(0.0, 1.0 - pow(z1 * 2.0 / 0.88, 2.0))) if absf(z1) < 0.44 else 1.0)
		for x: float in [-1.0, 1.0]:
			var q := [Vector3(x, y0, z0), Vector3(x, top, z0), Vector3(x, top, z1), Vector3(x, y1, z1)]
			for e: int in ([0, 1, 2, 0, 2, 3] if x < 0.0 else [0, 2, 1, 0, 3, 2]):
				st.set_normal(Vector3(x, 0, 0))
				st.set_color(c)
				st.set_uv2(Vector2.ZERO)
				st.add_vertex(q[e])
		var under := [Vector3(-1, y0, z0), Vector3(1, y0, z0), Vector3(1, y1, z1), Vector3(-1, y1, z1)]
		for e: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.DOWN)
			st.set_color(c.darkened(0.25))
			st.set_uv2(Vector2.ZERO)
			st.add_vertex(under[e])
	var m := st.commit()
	m.surface_set_material(0, mat)
	return m

# ------------------------------------------------------------------ mountains

## A range on the horizon: a ring of ridged ground between two radii, cut into slices that cull.
func mountains(r0: float, r1: float, from_deg: float, to_deg: float, base: float, high: float, seed_value: int, mat: Material, sharp: float = 1.0) -> void:
	var f := FastNoiseLite.new()
	f.seed = seed_value
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	f.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	f.fractal_octaves = 5
	f.fractal_gain = 0.44  # more, and the crests turn into needles
	f.frequency = 1.0 / ((r1 - r0) * 0.75)
	var slices := maxi(1, int((to_deg - from_deg) / 30.0))
	for sl in slices:
		var a0 := deg_to_rad(lerpf(from_deg, to_deg, float(sl) / slices))
		var a1 := deg_to_rad(lerpf(from_deg, to_deg, float(sl + 1) / slices))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for x in peak_steps + 1:
			var a := lerpf(a0, a1, float(x) / peak_steps)
			for y in peak_rings:
				var u := float(y) / (peak_rings - 1)
				var r := lerpf(r0, r1, u) * (1.0 + 0.03 * sin(a * 23.0 + y * 1.3))
				var p := Vector3(sin(a) * r, 0, -cos(a) * r)
				var env := pow(sin(PI * clampf(u * 0.92 + 0.04, 0.0, 1.0)), 0.9)
				var fade := smoothstep(0.0, 0.12, (a - deg_to_rad(from_deg)) / deg_to_rad(maxf(1.0, to_deg - from_deg))) * smoothstep(0.0, 0.12, (deg_to_rad(to_deg) - a) / deg_to_rad(maxf(1.0, to_deg - from_deg))) if to_deg - from_deg < 359.0 else 1.0
				p.y = base + high * env * fade * pow(clampf(f.get_noise_2d(p.x, p.z) * 0.5 + 0.62, 0.0, 1.3), sharp + 0.6) * (0.75 + 0.35 * sin(a * 5.0 + seed_value))
				st.add_vertex(p)
		for x in peak_steps:
			for y in peak_rings - 1:
				var k := x * peak_rings + y
				for e: int in [k, k + 1, k + peak_rings, k + 1, k + peak_rings + 1, k + peak_rings]:
					st.add_index(e)
		st.generate_normals()
		add_mesh(st.commit(), mat, "Mountains%d_%d" % [seed_value, sl])

# ------------------------------------------------------------------ dressing

## A sponsor's board over the road from distance `s`; `cap` colours its top beam.
func board_over(s: float, cell: int, k: int, fr: Color, cap: Color) -> void:
	var i := path.index_at(s)
	if t.covered_at(i):
		return
	var w := t.wall_line(i) + 1.0
	var parts: Array = [[RedlineKit.box(Vector3(w * 2.0, 0.4, 0.5)), RedlineKit.at(0, 7.4, 0), fr, 0.0, 0.5], [RedlineKit.box(Vector3(w * 2.0, 0.5, 0.9)), RedlineKit.at(0, 11.4, 0), cap]]
	for side: float in [-1.0, 1.0]:
		parts.append([RedlineKit.box(Vector3(0.6, 14.0, 0.7)), RedlineKit.at(side * w, 4.6, 0), fr, 0.0, 0.5])
	add_mesh(RedlineKit.build(parts), null, "BoardFrame%d" % k, 520.0, true).transform = Transform3D(facing(i), path.positions[i])
	var b := QuadMesh.new()
	b.size = Vector2(w * 0.96, 3.6)
	for x: float in [-0.5, 0.5]:
		var c := (cell + int(x > 0.0) * 5) % 8
		var m := add_mesh(b, shader("board", {"atlas": load("res://assets/textures/redline/signs.jpg"), "cell": Vector4((c % 2) * 0.25, (c / 2) * 0.25, 0.25, 0.25)}), "Board%d_%d" % [k, int(x + 1.0)], 520.0)
		m.transform = Transform3D(facing(i), path.positions[i] + facing(i) * Vector3(x * w * 0.98, 9.3, 0.3))

## Flags on poles along both barriers; runs: [from m, to m, m between two].
func flag_rows(runs: Array, hues: Array[Color], far: float = 360.0) -> void:
	var pole := RedlineKit.build([[RedlineKit.tube(0.07, 0.05, 7.5, 6), RedlineKit.at(0, 3.75, 0), Color(0.75, 0.75, 0.78, 0.4), 0.0, 0.6]])
	var cloth := QuadMesh.new()
	cloth.size = Vector2(1.5, 3.6)
	cloth.subdivide_width = 4
	cloth.subdivide_depth = 2
	cloth.material = shader("flag", {})
	var poles: Array[Transform3D] = []
	var flags: Array[Transform3D] = []
	var cols := PackedColorArray()
	for run: Array in runs:
		var s: float = run[0]
		var k := 0
		while s < float(run[1]):
			var i := path.index_at(s)
			for side: float in [-1.0, 1.0]:
				var p := edge(i, side, 0.9)
				poles.append(Transform3D(facing(i), p))
				flags.append(Transform3D(facing(i) * Basis(Vector3.UP, 0.25), p + Vector3.UP * 5.6 + facing(i) * Vector3(0.8, 0, 0)))
				cols.append(hues[(k + int(side > 0.0)) % hues.size()])
			s += float(run[2])
			k += 1
	scatter("FlagPoles", pole, poles, far)
	scatter("Flags", cloth, flags, far, cols)

## The barrier line of another, higher stretch of road over this one: m of headroom (INF = open sky).
func headroom(i: int) -> float:
	var p := path.positions[posmod(i, path.count())]
	var best := INF
	for k in range(0, path.count(), 4):
		var q := path.positions[k]
		if q.y > p.y + 5.0 and Vector2(q.x - p.x, q.z - p.z).length() < t.wall_line(k) + t.wall_line(posmod(i, path.count())) + 14.0:
			best = minf(best, q.y - p.y)
	return best

## Rock standing right behind the barrier, `high` m, leaning and ledged, joined to the hill above.
## Uses the ground's own material, so the layers run on through both.
func cliff(node_name: String, from: int, to: int, side: float, high: Callable, relief: FastNoiseLite) -> void:
	const ROWS: Array[Vector2] = [Vector2(0.35, -0.06), Vector2(0.5, 0.05), Vector2(0.9, 0.16), Vector2(0.3, 0.3), Vector2(1.5, 0.42), Vector2(1.0, 0.56), Vector2(2.4, 0.7), Vector2(1.9, 0.84), Vector2(4.2, 0.95), Vector2(9.0, 1.0), Vector2(20.0, 1.0)]
	const STEP := 2
	var a := from
	while a < to:
		var b := mini(a + CHUNK, to)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var cols := 0
		var i := a
		while true:
			var k := mini(i, b)
			var h: float = high.call(k)
			var s := path.dists[posmod(k, path.count())]
			var ease := smoothstep(0.0, 14.0, float(k - from)) * smoothstep(0.0, 14.0, float(to - k))
			for r in ROWS.size():
				var q := ROWS[r]
				var y := q.y * h
				var out := q.x + (relief.get_noise_2d(s, y * 2.6 + side * 400.0) * 3.4 + 1.2) * clampf(r * 0.4, 0.0, 1.0)
				out = maxf(out, 0.35) + (1.0 - ease) * r * 1.6
				var p := edge(k, side, out)
				p.y = path.positions[posmod(k, path.count())].y + y * lerpf(0.25, 1.0, ease)
				if r >= ROWS.size() - 2:
					var hill := ground.at(p.x, p.z)
					p.y = hill - 1.2 if r == ROWS.size() - 1 else lerpf(p.y, hill + 0.5, 0.5)
				st.add_vertex(p)
			cols += 1
			if k >= b:
				break
			i += STEP
		var n := ROWS.size()
		for c in cols - 1:
			for r in n - 1:
				var v := c * n + r
				for e: int in ([v, v + n, v + 1, v + 1, v + n, v + n + 1] if side > 0.0 else [v, v + 1, v + n, v + 1, v + n + 1, v + n]):
					st.add_index(e)
		st.generate_normals()
		add_mesh(st.commit(), ground_mat, "%s%d_%d" % [node_name, int(side), a], 700.0, true)
		a = b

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
