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
}
const TUBE := 7.0  ## m: gallery ceiling over the road
const BAY := 9.0  ## m between gallery pillars

var ground: RedlineTerrain
var ground_mat: ShaderMaterial
var tree_mat: ShaderMaterial
var to_sun: Vector3
var _tree_xf: Dictionary = {}  ## card -> Array[Transform3D]
var _tree_col: Dictionary = {}

## Storm clouds take the sunbeams and most of the baked sunlight in the galleries with them.
func on_storm(on: bool) -> void:
	for m: ShaderMaterial in [road_mat, strip_mat]:
		m.set_shader_parameter("lamp_gain", look.lamp_gain * (0.4 if on else 1.0))
	for h in _halos:
		h.visible = not on and (GraphicsSettings.current == null or GraphicsSettings.current.light_cones)

func plan(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) + def.plan_origin

func from_plan(x: float, z: float, y: float = 0.0) -> Vector3:
	return Vector3(x - def.plan_origin.x, y, z - def.plan_origin.y)

func open_country(size: Vector2, cell: float, shape: Callable, rule: Callable) -> void:
	to_sun = t._moon.basis.z.normalized()
	ground = RedlineTerrain.new(-size * 0.5, size, cell, shape)
	ground.fit(path, t.wall_line, rule)
	storm_mats.append(ground_mat)
	tree_mat = shader("tree", {"atlas": load(TREES), "noise_tex": RedlineWorld.noise_texture()})

## Strips of ground from the barrier down to the terrain, so the road's edge is never a knife.
## `kind`: Callable(sample, side) -> metres wide (0 = none: bridges, open galleries).
func verges(width: Callable) -> void:
	var n := path.count()
	const STEP := 3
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
					for m: Vector2 in [Vector2(0.0, 0.0), Vector2(0.17, 0.03), Vector2(0.52, 0.5), Vector2(1.0, 1.0)]:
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

func flush_trees(far: float, quads: int = 3) -> void:
	for card: String in _tree_xf:
		var m := card_mesh(card, quads)
		m.surface_set_material(0, tree_mat)
		var order := range(_tree_xf[card].size())
		var xf: Array[Transform3D] = []
		var col := PackedColorArray()
		for i: int in order:
			xf.append(_tree_xf[card][i])
			col.append(_tree_col[card][i])
		scatter("Trees_" + card, m, xf, far, col, [], true)

# ------------------------------------------------------------------ galleries

## A gallery cut into the hillside: rock and vault on one side, an arcade open to the view (and the sun)
## on the other. `skin` colours the vault, `rock_roof` lays ground over it.
func gallery(q: Dictionary, skin: Color, light_col: Color, lamps: Color) -> void:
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
	var pillar := RedlineKit.build([
		[RedlineKit.box(Vector3(1.0, 4.6, 1.5)), RedlineKit.at(0.55, 3.0, 0), dark.lightened(0.25)],
		[RedlineKit.box(Vector3(1.0, 1.9, 0.6)), RedlineKit.at(0.55, 4.75, -0.95, Basis(Vector3.RIGHT, 0.62)), con],
		[RedlineKit.box(Vector3(1.0, 1.9, 0.6)), RedlineKit.at(0.55, 4.75, 0.95, Basis(Vector3.RIGHT, -0.62)), con],
		[RedlineKit.box(Vector3(1.0, 0.6, 2.0)), RedlineKit.at(0.55, 5.35, -1.9, Basis(Vector3.RIGHT, 0.25)), con],
		[RedlineKit.box(Vector3(1.0, 0.6, 2.0)), RedlineKit.at(0.55, 5.35, 1.9, Basis(Vector3.RIGHT, -0.25)), con]])
	for part in 1:
		pass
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
		xf.append(Transform3D(facing(i) * Basis.from_scale(Vector3(open, 1, 1)), edge(i, open)))
		var mid := path.index_at(s1 + BAY * 0.5)
		var sunny := to_sun.dot(path.right_at(mid) * open) > 0.12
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
			light.pool(s1, 0.5, 7.0, 0.8, lamps * 0.45)
		light.pool(s1, 0.5, 12.0, 1.4, light_col * 0.16)  # what the sunlit floor throws back
		s1 += BAY
		k += 1
	scatter("GalleryPillars", pillar, xf, 420.0, [], [], false, true, 160.0)
	scatter("GalleryLamps", RedlineKit.build([[RedlineKit.box(Vector3(2.4, 0.1, 0.3)), Transform3D(), RedlineKit.rough(lamps, 0.4), 3.0]]), lamp_xf, 300.0)
	if not shafts.is_empty():
		var beam := shader("shaft", {"tint": light_col})
		var quad := _shaft_mesh()
		quad.surface_set_material(0, beam)
		var before := root.get_child_count()
		scatter("SunShafts", quad, shafts, 170.0, [], [], false, false, 120.0)
		for c in range(before, root.get_child_count()):
			_halos.append(root.get_child(c))
	for e: int in [sp.x, sp.y]:
		_portal(posmod(e, path.count()), open, con, 1.0 if e == sp.x else -1.0)

## Unit prism of light: x along the road, y up, z the way the sun shines (0..1). Three slices.
static func _shaft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x: float in [-0.4, 0.0, 0.4]:
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(q)
			st.set_normal(Vector3.RIGHT)
			st.add_vertex(Vector3(x, q.y - 0.5, q.x))
	return st.commit()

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
	var mi := add_mesh(RedlineKit.build(parts), null, "Portal%d" % i, 700.0, true)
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
	scatter("ViaductPiers", RedlineKit.build([[RedlineKit.box(Vector3(2.0, 1.0, 3.6)), RedlineKit.at(0, 0.5, 0), c], [RedlineKit.box(Vector3(2.12, 0.016, 4.4)), RedlineKit.at(0, 0.99 - rise / 60.0, 0), c.lightened(0.12)]]), piers, 0.0, [], [], false, true)
	scatter("ViaductArches", _arch_mesh(rise, c), arches, 0.0, [], [], false, true)
	var strip := RedlineStrip.new()
	for side: float in [-1.0, 1.0]:
		strip.sweep(path, sp.x, sp.y, 4, side, t.wall_line, [[0.4, 0.2, stone, 0.0], [0.95, 0.2, stone, 0.0], [0.95, -0.7, stone, 0.0], [0.5, -0.95, stone, 0.0]])
	add_mesh(strip.commit(), strip_mat, "ViaductEdge", 700.0)

## One span, unit wide (x -1..1) and long (z -0.5..0.5): two faces and the curved underside.
static func _arch_mesh(rise: float, c: Color) -> ArrayMesh:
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
	m.surface_set_material(0, RedlineKit.material())
	return m

# ------------------------------------------------------------------ mountains

## A range on the horizon: a ring of ridged ground between two radii, cut into slices that cull.
func mountains(r0: float, r1: float, from_deg: float, to_deg: float, base: float, high: float, seed_value: int, mat: Material, sharp: float = 1.0) -> void:
	var f := FastNoiseLite.new()
	f.seed = seed_value
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	f.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	f.fractal_octaves = 5
	f.frequency = 1.0 / ((r1 - r0) * 0.75)
	const RINGS := 17
	var slices := maxi(1, int((to_deg - from_deg) / 30.0))
	var steps := 34
	for sl in slices:
		var a0 := deg_to_rad(lerpf(from_deg, to_deg, float(sl) / slices))
		var a1 := deg_to_rad(lerpf(from_deg, to_deg, float(sl + 1) / slices))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for x in steps + 1:
			var a := lerpf(a0, a1, float(x) / steps)
			for y in RINGS:
				var u := float(y) / (RINGS - 1)
				var r := lerpf(r0, r1, u) * (1.0 + 0.03 * sin(a * 23.0 + y * 1.3))
				var p := Vector3(sin(a) * r, 0, -cos(a) * r)
				var env := pow(sin(PI * clampf(u * 0.92 + 0.04, 0.0, 1.0)), 0.9)
				var fade := smoothstep(0.0, 0.12, (a - deg_to_rad(from_deg)) / deg_to_rad(maxf(1.0, to_deg - from_deg))) * smoothstep(0.0, 0.12, (deg_to_rad(to_deg) - a) / deg_to_rad(maxf(1.0, to_deg - from_deg))) if to_deg - from_deg < 359.0 else 1.0
				p.y = base + high * env * fade * pow(clampf(f.get_noise_2d(p.x, p.z) * 0.5 + 0.62, 0.0, 1.3), sharp + 0.6) * (0.75 + 0.35 * sin(a * 5.0 + seed_value))
				st.add_vertex(p)
		for x in steps:
			for y in RINGS - 1:
				var k := x * RINGS + y
				for e: int in [k, k + 1, k + RINGS, k + 1, k + RINGS + 1, k + RINGS]:
					st.add_index(e)
		st.generate_normals()
		add_mesh(st.commit(), mat, "Mountains%d_%d" % [seed_value, sl])
