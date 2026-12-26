extends RedlineWorld
## Neon Bay: a wet city at night. Boulevard canyon, an elevated expressway that crosses over the start
## straight, a harbour front, a suspension bridge and a long strobing tunnel.

const GROUND_Y := -0.35
const WATER_Y := -5.0
const ATLAS := "res://assets/textures/redline/signs.jpg"
const SIDEWALK := 5.0
const CITY_HALF := 760.0
const OCC := 10.0  ## m: building occupancy grid
const TUNNEL_TOP := 7.2
const LAMP_EVERY := 32.0
const HUES: Array[float] = [0.5, 0.92, 0.56, 0.78, 0.08, 0.86]

var facade: ShaderMaterial
var signs: ShaderMaterial
var paint := {  ## surface colours; Crown City gives this city a sunny set
	"ground": Color(0.055, 0.055, 0.07, 0.35), "quay": Color(0.12, 0.12, 0.14, 0.8), "deck": Color(0.3, 0.31, 0.35, 1.0), "deck_line": Color(0.15, 0.4, 1.0, 0.0),
	"deck_glow": 2.2, "pier": Color(0.27, 0.28, 0.31, 0.85), "ledge_a": Color(0.17, 0.17, 0.21), "ledge_b": Color(0.3, 0.26, 0.26),
	"tile": Color(0.34, 0.36, 0.42, 0.25), "vault": Color(0.07, 0.075, 0.09, 0.6), "line_l": Color(0.1, 0.8, 1.0, 0.0), "line_r": Color(1.0, 0.15, 0.55, 0.0),
	"rib_a": Color(0.75, 0.9, 1.0), "rib_b": Color(1.0, 0.3, 0.65), "shell": Color(0.2, 0.2, 0.23, 1.0), "portal": Color(0.1, 0.1, 0.13, 0.5), "portal_line": Color(1.0, 0.1, 0.45, 0.3)}
const FRONT_WING := 9.0  ## m of wall beside a tunnel mouth
var sunlit := false  ## the towers throw shadows
var _occ: Dictionary = {}
var _b_xf: Array[Transform3D] = []
var _b_data := PackedColorArray()
var _s_xf: Array[Transform3D] = []  # tall signs
var _s_col := PackedColorArray()
var _s_cell := PackedColorArray()
var _w_xf: Array[Transform3D] = []  # wide boards
var _w_col := PackedColorArray()
var _w_cell := PackedColorArray()

func barrier(i: int, _side: float) -> StringName:
	if t.in_piece(i, "tunnel"):
		return &"none"
	if t.in_piece(i, "bridge", 30.0):
		return &"railing"
	if t.in_piece(i, "waterfront"):
		return &"railing"
	return &"neon"

func probe_spots() -> PackedFloat32Array:
	var tun := def.piece("tunnel")
	return PackedFloat32Array([30.0, 330.0, 760.0, 1300.0, 1800.0, 2120.0, 2560.0,
		float(tun["from"]) + 120.0, float(tun["from"]) + 300.0])

const BY_DAY := {"ground": Color(0.34, 0.34, 0.35, 0.8), "quay": Color(0.42, 0.42, 0.42, 0.9), "deck": Color(0.55, 0.56, 0.58, 1.0), "deck_glow": 0.5, "pier": Color(0.52, 0.53, 0.55, 0.85),
	"ledge_a": Color(0.42, 0.41, 0.4), "ledge_b": Color(0.52, 0.48, 0.44), "shell": Color(0.45, 0.45, 0.47, 1.0), "portal": Color(0.3, 0.3, 0.33, 0.6)}

func night_glow() -> Color:
	return Color(0.2, 0.13, 0.26)

func own_lamps() -> bool:
	return true

func dress() -> void:
	facade = shader("facade")
	if not look.night:
		paint.merge(BY_DAY, true)
		sunlit = true
		awning_dim = 0.15
		facade = shader("facade_day", {"noise_tex": SurfaceValues.NOISE})
	signs = shader("sign", {"atlas": load(ATLAS)})
	_grandstands()
	_ground()
	_deck()
	_tunnel()
	_bridge()
	_wheel()
	_canyon()
	_city()
	_skyline()
	_lamps()
	_arches()
	_boards()
	if look.night:
		_holograms()
	_people()
	_highways()
	if look.night:
		_beams()
	_flush()

## World point -> the plan drawing's coordinates.
func plan(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) + def.plan_origin

func is_water(p: Vector3) -> bool:
	var q := plan(p)
	return q.x < -455.0 + 14.0 * sin(q.y * 0.02) and (q.x < -650.0 or (q.y < 352.0 and q.y > -236.0))

# ------------------------------------------------------------------ ground and water

func _ground() -> void:
	const S := 40.0
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var n := int(CITY_HALF * 2.0 / S)
	for x in n:
		for z in n:
			var p := Vector3((x - n * 0.5) * S, GROUND_Y, (z - n * 0.5) * S)
			if is_water(p + Vector3(S, 0, S) * 0.5):
				continue
			var q := [p, p + Vector3(S, 0, 0), p + Vector3(S, 0, S), p, p + Vector3(S, 0, S), p + Vector3(0, 0, S)]
			for e: Vector3 in q:
				v.append(e)
				c.append(paint["ground"])
	add_mesh(_plain(v, c), RedlineKit.material(), "Ground")
	var quay := PackedVector3Array()
	var qc := PackedColorArray()
	for x in n:  # a stone face wherever land meets water
		for z in n:
			var p := Vector3((x - n * 0.5) * S, GROUND_Y, (z - n * 0.5) * S)
			var here := is_water(p + Vector3(S, 0, S) * 0.5)
			for d: Array in [[Vector3(S, 0, 0), Vector3(S, 0, 0), Vector3(S, 0, S)], [Vector3(0, 0, S), Vector3(0, 0, S), Vector3(S, 0, S)]]:
				if here != is_water(p + Vector3(S, 0, S) * 0.5 + (d[0] as Vector3)):
					var a := p + (d[1] as Vector3)
					var b := p + (d[2] as Vector3)
					var down := Vector3.UP * (WATER_Y - 1.0)
					for e: Vector3 in [a, b, b + down, a, b + down, a + down, b, a, a + down, b, a + down, b + down]:
						quay.append(e)
						qc.append(paint["quay"])
	add_mesh(_plain(quay, qc), RedlineKit.material(), "Quay")
	_open_water()

func _open_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(3200, 3200)
	var water := shader("water", {"noise_tex": SurfaceValues.NOISE, "city": 1.0, "ripple": 0.3})
	var sea := add_mesh(plane, water, "Water")
	sea.position = Vector3(-900, WATER_Y, 0)
	sea.set_meta(FlatMirror.FLAT, WATER_Y)

static func _plain(v: PackedVector3Array, c: PackedColorArray) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in v.size():
		st.set_color(c[i])
		st.set_uv2(Vector2.ZERO)
		st.add_vertex(v[i])
	st.generate_normals()
	return st.commit()

# ------------------------------------------------------------------ expressway

## The road's body wherever it stands off the ground: fascia with a light line, soffit, and piers.
func _deck() -> void:
	var con: Color = paint["deck"]
	var line: Color = paint["deck_line"]
	var glow: float = paint["deck_glow"]
	var prof := [[0.3, 0.7, con, 0.0], [0.75, 0.7, con, 0.0], [0.95, 0.1, con, 0.0], [0.95, -0.7, con, 0.0], [0.97, -0.74, line, glow], [0.97, -0.86, line, glow],
		[0.9, -0.95, con, 0.0], [-1.6, -1.9, con, 0.0], [-INF, -1.9, con, 0.0]]
	var n := path.count()
	for from in range(0, n, CHUNK):
		var strip := RedlineStrip.new()
		var a := from
		var to := mini(from + CHUNK, n)
		while a < to:
			while a < to and (path.positions[a].y < 0.9 or t.in_piece(a, "tunnel")):
				a += 2
			var b := a
			while b < to and path.positions[b].y >= 0.9 and not t.in_piece(b, "tunnel"):
				b += 2
			if b > a:
				for side: float in [-1.0, 1.0]:
					strip.sweep(path, a, mini(b, to), 4, side, t.wall_line, prof)
			a = maxi(b, a + 2)
		if not strip.is_empty():
			add_mesh(strip.commit(), strip_mat, "Deck%d" % (from / CHUNK), 620.0)
	var con2: Color = paint["pier"]
	var pier := RedlineKit.build([
		[RedlineKit.tube(1.5, 1.3, 1.0, 10), RedlineKit.at(0, 0.5, 0), con2],
		[RedlineKit.box(Vector3(3.4, 0.03, 3.4)), RedlineKit.at(0, 0.02, 0), Color(0.2, 0.5, 1.0, 0.5), 0.6]])
	var cap := RedlineKit.build([[RedlineKit.box(Vector3(17, 1.3, 2.6)), RedlineKit.at(0, -0.65, 0), con2],
		[RedlineKit.box(Vector3(9, 1.2, 2.4)), RedlineKit.at(0, -1.8, 0), con2]])
	var piers: Array[Transform3D] = []
	var caps: Array[Transform3D] = []
	for s in range(0, int(path.length), 34):
		var i := path.index_at(s)
		var top := path.positions[i].y - 1.9
		if top < 2.6 or t.in_piece(i, "bridge"):
			continue
		var foot := Vector3(path.positions[i].x, GROUND_Y, path.positions[i].z)
		if _road_under(foot, i) < 5.0:
			continue
		if is_water(foot):
			foot.y = WATER_Y - 1.0
		caps.append(Transform3D(facing(i), Vector3(foot.x, top, foot.z)))
		piers.append(Transform3D(facing(i) * Basis.from_scale(Vector3(1, top - 2.0 - foot.y, 1)), foot))
	scatter("Piers", pier, piers, 480.0)
	scatter("PierCaps", cap, caps, 480.0)

## Distance to the barrier line of any other, lower stretch of road.
func _road_under(p: Vector3, i: int) -> float:
	var best := INF
	for k in range(0, path.count(), 6):
		var apart := absi(posmod(k - i + path.count() / 2, path.count()) - path.count() / 2)
		if apart > 60 and path.positions[k].y < path.positions[i].y - 5.0:
			best = minf(best, Vector2(path.positions[k].x - p.x, path.positions[k].z - p.z).length() - t.wall_line(k))
	return best

# ------------------------------------------------------------------ tunnel

func _tunnel() -> void:
	var sp := span(def.piece("tunnel"))
	var tile: Color = paint["tile"]
	var dark: Color = paint["vault"]
	var cyan: Color = paint["line_l"]
	var pink: Color = paint["line_r"]
	var out: Color = paint["shell"]
	var a := sp.x
	while a < sp.y:
		var b := mini(a + CHUNK, sp.y)
		var strip := RedlineStrip.new()
		for side: float in [-1.0, 1.0]:
			var glow := cyan if side < 0.0 else pink
			strip.sweep(path, a, b, 4, side, t.wall_line, [[0.0, 0.0, dark, 0.0], [0.04, 0.9, dark, 0.0], [0.2, 0.95, dark, 0.0],
				[0.2, 1.05, glow, 3.0], [0.2, 1.17, glow, 3.0], [0.2, 1.2, tile, 0.0], [0.1, 4.3, tile, 0.0], [-0.5, 5.2, dark, 0.0],
				[-0.52, 5.3, glow, 2.2], [-0.56, 5.38, glow, 2.2], [-2.6, 6.7, dark, 0.0], [-INF, TUNNEL_TOP, dark, 0.0]])
			strip.sweep(path, a, b, 8, side, t.wall_line, [[-INF, TUNNEL_TOP + 1.8, out, 0.0], [2.2, TUNNEL_TOP + 1.6, out, 0.0], [2.2, GROUND_Y - 1.0, out, 0.0]], false)
		add_mesh(strip.commit(), strip_mat, "Tunnel%d" % a, 620.0)
		a = b
	light.shade(float(def.piece("tunnel")["from"]), float(def.piece("tunnel")["to"]), 0.0, 14.0)
	# Ribs of light every few metres: at 300 km/h they strobe.
	var ribs: Array[Transform3D] = []
	var tint := PackedColorArray()
	var s := float(def.piece("tunnel")["from"]) + 5.0
	var k := 0
	while s < float(def.piece("tunnel")["to"]) - 3.0:
		var i := path.index_at(s)
		var c := (paint["rib_a"] as Color).lerp(paint["rib_b"], 0.5 + 0.5 * sin(k * 0.24))
		ribs.append(Transform3D(facing(i) * Basis.from_scale(Vector3(t.wall_line(i), 1, 1)), path.positions[i]))
		tint.append(c)
		light.pool(s, 0.5, 8.5, 0.95, c * 1.5)
		for side: float in [-1.0, 1.0]:
			light.mirror(side, s - 1.0, s + 1.0, 4.0, 14.0, c * 1.6)
		s += 13.0
		k += 1
	for side: float in [-1.0, 1.0]:
		light.mirror(side, float(def.piece("tunnel")["from"]), float(def.piece("tunnel")["to"]), 0.8, 1.9, (cyan if side < 0.0 else pink) * 0.9)
	var white := Color(1, 1, 1, 0.3)
	var rib := RedlineKit.build([
		[RedlineKit.box(Vector3(1.3, 0.1, 0.42)), RedlineKit.at(0, TUNNEL_TOP - 0.2, 0), white, 4.0],
		[RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(-0.965, 4.4, 0), Vector3(-0.8, 6.45, 0), 0.16), white, 2.4],
		[RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(0.965, 4.4, 0), Vector3(0.8, 6.45, 0), 0.16), white, 2.4]])
	scatter("TunnelRibs", rib, ribs, 420.0, tint, [], false, false, 160.0)
	for end: int in [sp.x, sp.y]:
		var i := posmod(end, path.count())
		var w := t.wall_line(i)
		var fr: Color = paint["portal"]
		var red: Color = paint["portal_line"]
		var parts: Array = stone_front(w, fr) if sunlit else [
			[RedlineKit.box(Vector3(9.0, 13.0, 3.0)), RedlineKit.at(-w - 4.7, 6.0, 0), fr], [RedlineKit.box(Vector3(9.0, 13.0, 3.0)), RedlineKit.at(w + 4.7, 6.0, 0), fr],
			[RedlineKit.box(Vector3(w * 2.0 + 18.0, 5.2, 3.0)), RedlineKit.at(0, TUNNEL_TOP + 2.8, 0), fr]]
		for z: float in ([] if sunlit else [-1.6, 1.6]):
			parts.append([RedlineKit.box(Vector3(0.22, 7.2, 0.12)), RedlineKit.at(-w - 0.05, 3.6, z), red, 4.0])
			parts.append([RedlineKit.box(Vector3(0.22, 7.2, 0.12)), RedlineKit.at(w + 0.05, 3.6, z), red, 4.0])
			parts.append([RedlineKit.box(Vector3(w * 2.0 + 0.3, 0.22, 0.12)), RedlineKit.at(0, TUNNEL_TOP + 0.1, z), red, 4.0])
		var mi := add_mesh(RedlineKit.build(parts, stone_mat if sunlit else null), null, "Portal%d" % i, 700.0)
		mi.transform = Transform3D(facing(i), path.positions[i])
		var face := facing(i) * Basis(Vector3.UP, 0.0 if end == sp.x else PI)
		_wide(Transform3D(face * Basis.from_scale(Vector3(13.0, 3.6, 1)), path.positions[i] + Vector3.UP * (TUNNEL_TOP + 2.9) + face.z * 1.66), 7 if end == sp.x else 5, 1.0)

## A tunnel mouth of cut stone for a city by day: wings on a dark plinth, pilasters, a cornice that
## throws a shadow, a parapet, and voussoirs over the road. `w`: half the opening.
static func stone_front(w: float, c: Color) -> Array:
	var stone := RedlineKit.rough(c, 0.9)
	var wide := w * 2.0 + FRONT_WING * 2.0
	var top := TUNNEL_TOP + 5.4
	var parts: Array = [
		[RedlineKit.box(Vector3(wide, top - TUNNEL_TOP - 0.2, 3.0)), RedlineKit.at(0, (top + TUNNEL_TOP + 0.2) * 0.5, 0), stone],
		[RedlineKit.box(Vector3(wide + 1.6, 0.35, 4.4)), RedlineKit.at(0, top + 0.17, 0), stone.lightened(0.18)],
		[RedlineKit.box(Vector3(wide + 1.0, 0.3, 3.8)), RedlineKit.at(0, top - 0.15, 0), stone.lightened(0.05)],
		[RedlineKit.box(Vector3(wide, 1.0, 1.2)), RedlineKit.at(0, top + 0.85, 0), stone],
		[RedlineKit.box(Vector3(wide + 0.3, 0.2, 1.6)), RedlineKit.at(0, top + 1.45, 0), stone.lightened(0.15)],
		[RedlineKit.box(Vector3(w * 2.0 + 1.6, 0.9, 3.5)), RedlineKit.at(0, TUNNEL_TOP + 0.55, 0), stone.darkened(0.22)]]
	for side: float in [-1.0, 1.0]:
		parts.append([RedlineKit.box(Vector3(FRONT_WING, TUNNEL_TOP + 7.0, 3.0)), RedlineKit.at(side * (w + FRONT_WING * 0.5 + 0.1), TUNNEL_TOP * 0.5 - 3.3, 0), stone])
		parts.append([RedlineKit.box(Vector3(FRONT_WING + 0.4, 6.5, 3.9)), RedlineKit.at(side * (w + FRONT_WING * 0.5 + 0.3), -1.9, 0), stone.darkened(0.35)])
		for x: float in [0.75, FRONT_WING * 0.5, FRONT_WING - 0.6]:
			parts.append([RedlineKit.box(Vector3(1.1, top - 0.3, 4.0)), RedlineKit.at(side * (w + x), (top - 0.3) * 0.5, 0), stone.lightened(0.08)])
			parts.append([RedlineKit.box(Vector3(1.5, 0.35, 4.3)), RedlineKit.at(side * (w + x), top - 0.95, 0), stone.lightened(0.18)])
	return parts

# ------------------------------------------------------------------ bridge

const TOWER_H := 62.0
const SAG := 7.0  ## m of cable above the deck at mid span

func _bridge() -> void:
	var sp := span(def.piece("bridge"))
	var n := sp.y - sp.x
	var t0 := sp.x + int(n * 0.2)
	var t1 := sp.x + int(n * 0.8)
	var steel := Color(0.32, 0.34, 0.4, 0.45)
	var led := Color(0.35, 0.7, 1.0, 0.3)
	for i: int in [t0, t1]:
		var w := t.wall_line(i) + 2.6
		var y0 := WATER_Y - 2.0 - path.positions[posmod(i, path.count())].y
		var parts: Array = []
		for side: float in [-1.0, 1.0]:
			parts.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(side * (w + 2.0), y0, 0), Vector3(side * w, TOWER_H, 0), 3.2), steel, 0.0, 0.3])
			for z: float in [-1.68, 1.68]:
				parts.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(side * w, 2.0, z), Vector3(side * w, TOWER_H, z), 0.25), led, 3.0])
			parts.append([RedlineKit.box(Vector3(9.0, 5.0, 14.0)), RedlineKit.at(side * (w + 2.0), y0 + 3.0, 0), Color(0.25, 0.25, 0.27, 0.9)])
			parts.append([ThemeKit.sphere(0.7, -1.0, 8), RedlineKit.at(side * w, TOWER_H + 2.0, 0), Color(1, 0.05, 0.05, 0.4), 6.0])
		for y: float in [13.0, 33.0, 53.0]:
			parts.append([RedlineKit.box(Vector3(w * 2.0, 2.6, 2.2)), RedlineKit.at(0, y, 0), steel, 0.0, 0.3])
			parts.append([RedlineKit.box(Vector3(w * 2.0 - 3.2, 0.22, 2.3)), RedlineKit.at(0, y - 1.35, 0), led, 3.0])
		var mi := add_mesh(RedlineKit.build(parts), null, "BridgeTower%d" % i, 0.0)
		mi.transform = Transform3D(facing(i), path.positions[posmod(i, path.count())])
	# Main cables hang between the towers and run down to the abutments; pearls of light along them.
	var cable: Array = []
	var pearls: Array[Transform3D] = []
	var hang: Array[Transform3D] = []
	var unit := RedlineKit.box(Vector3.ONE)
	for side: float in [-1.0, 1.0]:
		var last := Vector3.INF
		for k in range(sp.x, sp.y + 1, 5):
			var p := edge(k, side, 2.4, _cable_h(k, sp, t0, t1))
			if last != Vector3.INF:
				cable.append([unit, RedlineKit.beam(last, p, 0.55), Color(0.4, 0.42, 0.47, 0.5), 0.0, 0.4])
			last = p
			pearls.append(Transform3D(Basis(), p + Vector3.UP * 0.5))
			var deck := edge(k, side, 1.2, 0.0)
			if p.y - deck.y > 2.5:
				hang.append(RedlineKit.beam(deck, p, 0.09))
	add_mesh(RedlineKit.build(cable), null, "BridgeCables", 0.0)
	scatter("BridgePearls", RedlineKit.build([[ThemeKit.sphere(0.42, -1.0, 6), Transform3D(), Color(0.75, 0.88, 1.0, 0.3), 9.0]]), pearls, 0.0)
	scatter("BridgeHangers", RedlineKit.build([[unit, Transform3D(), Color(0.5, 0.52, 0.58, 0.5), 0.0, 0.4]]), hang, 420.0)
	for side: float in [-1.0, 1.0]:
		light.mirror(side, float(def.piece("bridge")["from"]), float(def.piece("bridge")["to"]), 0.4, 1.6, Color(0.02, 0.05, 0.1))

func _cable_h(k: int, sp: Vector2i, t0: int, t1: int) -> float:
	if k < t0:
		return lerpf(1.0, TOWER_H - 1.0, pow(float(k - sp.x) / (t0 - sp.x), 1.35))
	if k > t1:
		return lerpf(1.0, TOWER_H - 1.0, pow(float(sp.y - k) / (sp.y - t1), 1.35))
	var u := float(k - t0) / (t1 - t0) * 2.0 - 1.0
	return SAG + (TOWER_H - 1.0 - SAG) * u * u

# ------------------------------------------------------------------ buildings

func _free(xf: Transform3D, w: float, d: float) -> bool:
	for x: float in [-0.5, 0.0, 0.5]:
		for z: float in [-0.5, 0.0, 0.5]:
			var p := xf * Vector3(x * w, 0, z * d)
			if _occ.has(Vector2i(floori(p.x / OCC), floori(p.z / OCC))) or is_water(p):
				return false
			if gap(p, 60.0) < 3.4:
				return false
	return true

## Clutter keeps to the pavement; past it, only where no building has its ground.
func built_on(p: Vector3, r: float) -> bool:
	return gap(p, 20.0) + r > SIDEWALK - 0.4 and _occ.has(Vector2i(floori(p.x / OCC), floori(p.z / OCC)))

func stand_on(s: float, side: float, out: float) -> Vector3:
	var i := path.index_at(s)
	if under_roof(i) or path.positions[i].y > 1.2:
		return Vector3.INF
	var p := edge(i, side, out) + path.dirs[i] * (s - path.dists[i])
	p.y = GROUND_Y
	return Vector3.INF if is_water(p) else p

func paved_at(_p: Vector3) -> bool:
	return true

func _claim(xf: Transform3D, w: float, d: float) -> void:
	for x in range(int(ceil(w / OCC)) + 1):
		for z in range(int(ceil(d / OCC)) + 1):
			var p := xf * Vector3(minf(x * OCC, w) - w * 0.5, 0, minf(z * OCC, d) - d * 0.5)
			_occ[Vector2i(floori(p.x / OCC), floori(p.z / OCC))] = true

## A tower of stacked boxes: podium, shaft, setbacks, a mast on the tall ones.
func _tower(xf: Transform3D, w: float, d: float, h: float, lit: float, near: bool = false) -> Vector2:
	var sid := rng.randf()
	var style := rng.randf()
	var hue := HUES[rng.randi() % HUES.size()] if rng.randf() < 0.24 else -1.0
	var parts: Array = []  # [w, d, y0, y1]
	if h < 40.0:
		parts = [[w, d, 0.0, h]]
	elif rng.randf() < 0.5 and not near:
		parts = [[w, d, 0.0, h * 0.22], [w * 0.82, d * 0.82, h * 0.22, h * 0.78], [w * 0.6, d * 0.6, h * 0.78, h]]
	else:
		parts = [[w, d, 0.0, h * 0.86], [w * 0.7, d * 0.7, h * 0.86, h]]
	if h > mast_from:
		parts.append([1.4, 1.4, h, h * 1.17])
	for q: Array in parts:
		_b_xf.append(Transform3D(xf.basis * Basis.from_scale(Vector3(q[0], q[3] - q[2], q[1])), xf.origin + Vector3.UP * float(q[2])))
		_b_data.append(Color(sid, style, lit if float(q[0]) > 2.0 else 0.0, hue if float(q[0]) > 2.0 else -1.0))
	return Vector2(style, float(parts[0][3]))

var mast_from := 95.0  ## m: towers this high carry a mast
const FLOORS := Vector3(3.4, 3.8, 3.6)  ## m per floor of the three facade styles (facade.gdshader)
var awnings: Array[Color] = SIGN_COLORS  ## before `awning_dim`
var awning_dim: float = 0.45
var _r_xf: Array[Transform3D] = []
var _r_col := PackedColorArray()

func _block(xf: Transform3D, at: Vector3, size: Vector3, c: Color, tilt: float = 0.0) -> void:
	_r_xf.append(Transform3D(xf.basis * Basis(Vector3.RIGHT, tilt) * Basis.from_scale(size), xf * at))
	_r_col.append(c)

## What sticks out of a front: cornices, ledges, fins, balconies, awnings, air conditioners.
func _relief(xf: Transform3D, w: float, d: float, kind: Vector2, towards: Vector3) -> void:
	var z := signf((xf.affine_inverse() * towards).z)
	var f := FLOORS.x if kind.x < 0.4 else (FLOORS.y if kind.x < 0.72 else FLOORS.z)
	var front := z * d * 0.5
	var stone := (paint["ledge_a"] as Color).lerp(paint["ledge_b"], rng.randf())
	var top := minf(kind.y, 60.0)
	_block(xf, Vector3(0, 5.5, front + z * 0.35), Vector3(w + 0.5, 0.45, 0.9), stone)
	var y := f * 4.0
	while y < top - 1.0:
		_block(xf, Vector3(0, y, front + z * 0.18), Vector3(w + 0.3, 0.3, 0.5), stone)
		y += f * (2.0 if kind.x < 0.72 else 3.0)
	if kind.x >= 0.4 and rng.randf() < 0.7:
		var n := int(w / 5.0)
		for k in n + 1:
			_block(xf, Vector3((float(k) / n - 0.5) * w, (top + 5.5) * 0.5, front + z * 0.3), Vector3(0.32, top - 5.5, 0.6), stone.darkened(0.2))
	elif kind.x < 0.4:
		var cols := maxi(1, int(w / 3.0))
		for k in 7:
			var x := (float(rng.randi() % cols) + 0.5) / cols * w - w * 0.5
			var fy := f * float(rng.randi_range(2, maxi(2, int(minf(top, 30.0) / f) - 1)))
			_block(xf, Vector3(x, fy + 0.15, front + z * 0.65), Vector3(2.7, 0.14, 1.3), stone)
			_block(xf, Vector3(x, fy + 0.7, front + z * 1.27), Vector3(2.7, 1.0, 0.06), stone.lightened(0.15))
	for k in 5:
		_block(xf, Vector3(rng.randf_range(-0.45, 0.45) * w, rng.randf_range(7.0, minf(top, 26.0)), front + z * 0.3), Vector3(0.95, 0.7, 0.55), Color(0.34, 0.35, 0.37))
	var sh := int(w / 6.0)
	for k in sh:
		if rng.randf() < 0.55:
			var c := awnings[rng.randi() % awnings.size()].darkened(awning_dim)
			_block(xf, Vector3((k + 0.5) * 6.0 - w * 0.5, 3.75, front + z * 0.95), Vector3(4.8, 0.1, 1.9), c, z * 0.28)

## Where no buildings stand by the road.
func _unbuilt(i: int, side: float) -> bool:
	return t.in_piece(i, "bridge", 40.0) or t.in_piece(i, "waterfront", 20.0) and side > 0.0

## Buildings shoulder to shoulder along the road, signs out over the pavement.
func _canyon() -> void:
	for side: float in [-1.0, 1.0]:
		var s := 6.0
		while s < path.length - 10.0:
			var w := rng.randf_range(17.0, 30.0)
			var d := rng.randf_range(16.0, 26.0)
			var i := path.index_at(s + w * 0.5)
			if _unbuilt(i, side):
				s += 20.0
				continue
			var main := t.in_piece(i, "canyon")
			var out := SIDEWALK + d * 0.5 + (0.0 if main else rng.randf_range(0.0, 10.0))
			if t.in_piece(i, "tunnel"):
				out += 3.0
			var p := edge(i, side, out)
			p.y = GROUND_Y
			var xf := Transform3D(facing(i), p)
			# the box's x axis runs across the road here: swap so `w` is along it
			xf.basis = xf.basis * Basis(Vector3.UP, PI * 0.5)
			if not _free(xf, w, d):
				s += 9.0
				continue
			var h := rng.randf_range(34.0, 80.0) if main else rng.randf_range(22.0, 62.0)
			h += maxf(0.0, path.positions[i].y)
			if rng.randf() < 0.16:
				h *= 1.7
			_claim(xf, w, d)
			var kind := _tower(xf, w, d, h, rng.randf_range(0.25, 0.75), true)
			if not t.in_piece(i, "tunnel"):
				_relief(xf, w, d, kind, path.positions[i])
			if not t.in_piece(i, "tunnel"):
				_street_light(i, side, s, w, main)
			s += w + (rng.randf_range(0.5, 3.0) if main else rng.randf_range(3.0, 16.0))

## Neon on a building's front: tall signs across the pavement, their colour spilling on the road.
func _street_light(i: int, side: float, s: float, w: float, main: bool) -> void:
	var y0 := path.positions[i].y
	var warm := Color(1.0, 0.6, 0.32) * rng.randf_range(0.08, 0.26)
	light.mirror(side, s, s + w, 0.0, 4.5, warm + Color(0.06, 0.04, 0.1))
	light.mirror(side, s + 1.0, s + w - 1.0, 5.0, rng.randf_range(20.0, 44.0), Color(0.09, 0.085, 0.09))
	var count := rng.randi_range(1, 3) if main else rng.randi_range(0, 1)
	for k in count:
		var at_s := s + w * (float(k) + rng.randf_range(0.2, 0.8)) / count
		var j := path.index_at(at_s)
		var cell := rng.randi() % 16
		var h := rng.randf_range(7.0, 12.0)
		var y := y0 + rng.randf_range(5.0, 11.0) + h * 0.5
		var p := edge(j, side, rng.randf_range(2.6, 4.0))
		p.y = y
		_tall(Transform3D(facing(j) * Basis.from_scale(Vector3(h * 0.25, h, 1.0)), p), cell, rng.randf_range(0.8, 1.2), rng.randf() < 0.07)
		var c := SIGN_COLORS[cell]
		halo(p, 9.0, h * 1.9, c * 0.5)
		light.pool(at_s, 0.5 + side * 0.42, 11.0, 0.55, c * 0.42)
		light.mirror(side, at_s - 1.2, at_s + 1.2, y - y0 - h * 0.5, y - y0 + h * 0.5, c * 1.5)

const SIGN_COLORS: Array[Color] = [Color(1.0, 0.12, 0.5), Color(0.1, 0.85, 1.0), Color(1.0, 0.24, 0.08), Color(0.55, 0.28, 1.0),
	Color(0.2, 1.0, 0.5), Color(1.0, 0.62, 0.12), Color(0.2, 1.0, 0.9), Color(1.0, 0.9, 0.2), Color(0.2, 0.45, 1.0), Color(1.0, 0.18, 0.2),
	Color(1.0, 0.48, 0.12), Color(1.0, 0.2, 0.85), Color(0.35, 0.8, 1.0), Color(1.0, 0.78, 0.2), Color(0.75, 0.2, 1.0), Color(0.45, 1.0, 0.32)]
const BOARD_COLORS: Array[Color] = [Color(0.6, 0.2, 0.5), Color(1.0, 0.5, 0.3), Color(0.1, 0.8, 0.85), Color(1.0, 0.2, 0.1),
	Color(1.0, 0.65, 0.05), Color(0.6, 0.1, 0.9), Color(0.7, 0.85, 1.0), Color(1.0, 0.08, 0.1)]

func _tall(xf: Transform3D, cell: int, bright: float, flicker: bool) -> void:
	_s_xf.append(xf)
	_s_col.append(Color(bright, rng.randf_range(0.1, 1.0) if flicker else 0.0, 0))
	_s_cell.append(Color(0.5 + (cell % 8) / 16.0, (cell / 8) * 0.5, 1.0 / 16.0, 0.5))

func _wide(xf: Transform3D, cell: int, bright: float) -> void:
	_w_xf.append(xf)
	_w_col.append(Color(bright, 0, 0))
	_w_cell.append(Color((cell % 2) * 0.25, (cell / 2) * 0.25, 0.25, 0.25))

var core_at := Vector2(120, 120)  ## plan: the middle of town

## The blocks behind: a jittered grid, tallest in the middle of town.
func _city() -> void:
	const S := 46.0
	var n := int(CITY_HALF * 2.0 / S)
	for x in n:
		for z in n:
			var p := Vector3((x + 0.5 - n * 0.5) * S + rng.randf_range(-6, 6), GROUND_Y, (z + 0.5 - n * 0.5) * S + rng.randf_range(-6, 6))
			var near := gap(p, 200.0)
			if near < 24.0 or near >= 200.0 and rng.randf() < 0.55:
				continue
			var w := rng.randf_range(20.0, 34.0)
			var d := rng.randf_range(20.0, 34.0)
			var xf := Transform3D(Basis(Vector3.UP, 0.04 * rng.randf_range(-1, 1)), p)
			if not _free(xf, w, d):
				continue
			_claim(xf, w, d)
			var q := plan(p)
			var core := exp(-(q - core_at).length_squared() / 160000.0)
			_tower(xf, w, d, rng.randf_range(38.0, 90.0) + core * rng.randf_range(20.0, 150.0), rng.randf_range(0.2, 0.65))

## Far shores and suburbs: one draw of boxes beyond the fogged city.
func _skyline() -> void:
	var xf: Array[Transform3D] = []
	var data := PackedColorArray()
	for k in 260:
		var a := TAU * k / 260.0 + rng.randf() * 0.02
		var r := rng.randf_range(1080.0, 1500.0)
		var p := Vector3(cos(a) * r, WATER_Y, sin(a) * r)
		var h := rng.randf_range(40.0, 150.0) * (0.6 + 0.8 * pow(absf(sin(a * 2.5 + 0.7)), 2.0)) * (1.35 if p.x < 0.0 else 1.0)
		var w := rng.randf_range(28.0, 60.0)
		xf.append(Transform3D(Basis(Vector3.UP, -a) * Basis.from_scale(Vector3(w, h, w)), p))
		data.append(Color(rng.randf(), rng.randf(), rng.randf_range(0.3, 0.7), HUES[k % HUES.size()] if k % 5 == 0 else -1.0))
	scatter("Skyline", _unit(), xf, 0.0, [], data)

var _unit_mesh: ArrayMesh
func _unit() -> ArrayMesh:
	if _unit_mesh == null:
		_unit_mesh = RedlineKit.build([[RedlineKit.box(Vector3.ONE), RedlineKit.at(0, 0.5, 0), Color.WHITE]], facade)
	return _unit_mesh

# ------------------------------------------------------------------ lamps, arches, boards

func _lamps() -> void:
	var steel := Color(0.12, 0.13, 0.15, 0.5)
	var lamp := RedlineKit.build([
		[RedlineKit.tube(0.14, 0.08, 9.0, 6), RedlineKit.at(0, 4.5, 0), steel, 0.0, 0.5],
		[RedlineKit.box(Vector3(3.6, 0.1, 0.14)), RedlineKit.at(-1.7, 9.0, 0, Basis(Vector3.BACK, -0.08)), steel, 0.0, 0.5],
		[RedlineKit.box(Vector3(1.5, 0.08, 0.34)), RedlineKit.at(-3.2, 9.1, 0, Basis(Vector3.BACK, -0.08)), Color(1.0, 0.8, 0.55, 0.3), 6.0 if look.night else 0.0],
		[RedlineKit.box(Vector3(0.1, 2.6, 0.1)), RedlineKit.at(-0.16, 2.6, 0), Color(0.1, 0.7, 1.0, 0.3), 2.5]])
	var xf: Array[Transform3D] = []
	var n := int(path.length / LAMP_EVERY)
	for k in n:
		var s := (k + 0.5) * path.length / n
		var i := path.index_at(s)
		if t.in_piece(i, "tunnel", 6.0) or t.in_piece(i, "canyon") and _road_over(i):
			continue
		var side := 1.0 if k % 2 == 0 else -1.0
		xf.append(Transform3D(facing(i) * Basis(Vector3.UP, 0.0 if side > 0.0 else PI), edge(i, side, 0.75)))
		if not look.night:
			continue
		var c := look.lamp_color
		halo(edge(i, side, 0.75 - 3.2, 9.0), 6.5, 6.5, c * 0.75)
		light.pool(s, 0.5 + side * 0.24, 19.0, 0.9, c * 1.05)
		light.mirror(side, s - 0.8, s + 0.8, 7.0, 10.5, c * 2.4)
	scatter("Lamps", lamp, xf, 460.0)

func _road_over(i: int) -> bool:
	var p := path.positions[i]
	for k in range(0, path.count(), 6):
		if path.positions[k].y > p.y + 5.0 and Vector2(path.positions[k].x - p.x, path.positions[k].z - p.z).length() < t.wall_line(k) + 6.0:
			return true
	return false

## Frames of light over the boulevard and the descent to the harbour, close enough to feel.
func _arches() -> void:
	var dark := Color(0.06, 0.065, 0.08, 0.5)
	var white := Color(1, 1, 1, 0.3)
	var parts: Array = []
	for side: float in [-1.0, 1.0]:
		parts.append([RedlineKit.box(Vector3(0.06, 8.6, 0.8)), RedlineKit.at(side * 1.03, 4.3, 0), dark, 0.0, 0.5])
		for z: float in [-0.43, 0.43]:
			parts.append([RedlineKit.box(Vector3(0.018, 8.2, 0.08)), RedlineKit.at(side * 1.0, 4.2, z), white, 3.4])
	parts.append([RedlineKit.box(Vector3(2.12, 0.7, 0.8)), RedlineKit.at(0, 8.75, 0), dark, 0.0, 0.5])
	for z: float in [-0.43, 0.43]:
		parts.append([RedlineKit.box(Vector3(2.0, 0.1, 0.08)), RedlineKit.at(0, 8.38, z), white, 3.4])
	var mesh := RedlineKit.build(parts)
	var xf: Array[Transform3D] = []
	var tint := PackedColorArray()
	var spots: Array = []
	for k in 5:
		spots.append([190.0 + k * 34.0, Color(1.0, 0.1, 0.45).lerp(Color(0.15, 0.6, 1.0), k / 4.0)])
	for k in 4:
		spots.append([560.0 + k * 40.0, Color(0.1, 0.9, 0.9)])
	for k in 5:
		spots.append([1360.0 + k * 40.0, Color(1.0, 0.45, 0.08).lerp(Color(1.0, 0.08, 0.3), k / 4.0)])
	for k in 4:
		spots.append([2440.0 + k * 40.0, Color(0.5, 0.25, 1.0)])
	for e: Array in spots:
		var i := path.index_at(e[0])
		if _road_over(i):
			continue
		xf.append(Transform3D(facing(i) * Basis.from_scale(Vector3(t.wall_line(i) + 0.5, 1, 1)), path.positions[i] - Vector3.UP * 0.1))
		tint.append(e[1])
		light.pool(e[0], 0.5, 9.0, 1.0, (e[1] as Color) * 0.5)
		for side: float in [-1.0, 1.0]:
			light.mirror(side, float(e[0]) - 0.8, float(e[0]) + 0.8, 0.0, 9.0, (e[1] as Color) * 1.5)
	scatter("Arches", mesh, xf, 520.0, tint)

## LED boards: on frames over the road, and on the fronts of buildings that face the traffic.
func _boards(over: Array[float] = [455.0, 880.0, 1240.0, 1660.0, 2380.0, 2700.0, 3330.0], on_walls: int = 26) -> void:
	var fr := Color(0.07, 0.075, 0.09, 0.5)
	var k := 0
	for s in over:
		var i := path.index_at(s)
		var w := t.wall_line(i) + 0.9
		var parts: Array = [[RedlineKit.box(Vector3(w * 2.0, 0.5, 0.7)), RedlineKit.at(0, 7.4, 0), fr, 0.0, 0.5], [RedlineKit.box(Vector3(w * 2.0, 0.4, 0.5)), RedlineKit.at(0, 11.9, 0), fr, 0.0, 0.5]]
		for side: float in [-1.0, 1.0]:
			parts.append([RedlineKit.box(Vector3(0.7, 12.4, 0.8)), RedlineKit.at(side * w, 6.0, 0), fr, 0.0, 0.5])
			parts.append([RedlineKit.box(Vector3(0.12, 11.0, 0.12)), RedlineKit.at(side * (w - 0.38), 6.0, 0.44), BOARD_COLORS[k % 8], 3.0])
		var mi := add_mesh(RedlineKit.build(parts), null, "BoardFrame%d" % k, 520.0)
		mi.transform = Transform3D(facing(i), path.positions[i])
		for x: float in [-0.5, 0.5]:
			var bw := w - 0.7
			var c := (k * 3 + int(x > 0.0)) % 8
			_wide(Transform3D(facing(i) * Basis.from_scale(Vector3(bw, 4.2, 1)), path.positions[i] + facing(i) * Vector3(x * bw * 1.01, 9.7, 0.38)), c, 1.0)
			light.pool(s + 5.0, 0.5 + x * 0.5, 12.0, 0.6, BOARD_COLORS[c] * 0.4)
			light.mirror(signf(x), s - 1.5, s + 1.5, 7.0, 13.0, BOARD_COLORS[c] * 1.3)
		k += 1
	# Boards on walls, turned towards the cars.
	for j in on_walls:
		var s := 120.0 + j * (path.length - 200.0) / on_walls + rng.randf_range(-20, 20)
		var i := path.index_at(s)
		if t.in_piece(i, "tunnel", 20.0) or t.in_piece(i, "bridge", 20.0):
			continue
		var side := 1.0 if j % 2 == 0 else -1.0
		var h := rng.randf_range(7.0, 10.0)
		var p := edge(i, side, 4.0, rng.randf_range(13.0, 24.0))
		if gap(p, 30.0) < 2.0 or is_water(p):
			continue
		var c := rng.randi() % 8
		_wide(Transform3D(facing(i) * Basis(Vector3.UP, -side * 0.6) * Basis.from_scale(Vector3(h * 2.0, h, 1)), p + path.right_at(i) * side * h * 0.8), c, 0.9)
		light.mirror(side, s - 6.0, s + 6.0, p.y - path.positions[i].y - h * 0.5, p.y - path.positions[i].y + h * 0.5, BOARD_COLORS[c] * 0.8)
		light.pool(s, 0.5 + side * 0.4, 16.0, 0.6, BOARD_COLORS[c] * 0.25)

func _holograms() -> void:
	var k := 0
	for e: Array in [[150.0, -1.0, 34.0, 0], [330.0, 1.0, 40.0, 2], [1130.0, 1.0, 24.0, 5], [1770.0, 1.0, 30.0, 1], [2620.0, -1.0, 30.0, 3]]:
		var i := path.index_at(e[0])
		var cell: int = e[3]
		var m := shader("holo", {"atlas": load(ATLAS), "cell": Vector4((cell % 2) * 0.25, (cell / 2) * 0.25, 0.25, 0.25)})
		var q := QuadMesh.new()
		q.size = Vector2(34, 17)
		var mi := add_mesh(q, m, "Hologram%d" % k, 620.0)
		mi.transform = Transform3D(facing(i) * Basis(Vector3.UP, -float(e[1]) * 0.35), edge(i, e[1], 14.0, e[2]))
		k += 1

## Stands on the start straight; their ground is taken before the buildings go up.
func _grandstands() -> void:
	for e: Array in [[8.0, 1.0], [46.0, 1.0], [-62.0, -1.0]]:
		grandstand(e[0], e[1])
		for k in 5:
			var p := edge(path.index_at(float(e[0]) + k * 7.5), e[1], 6.0)
			_occ[Vector2i(floori(p.x / OCC), floori(p.z / OCC))] = true
			light.pool(float(e[0]) + k * 7.5, 0.5 + float(e[1]) * 0.45, 9.0, 0.5, Color(0.5, 0.48, 0.45))

## People under umbrellas on the pavements, some of the umbrellas lit.
func _people() -> void:
	var coat := Color(0.09, 0.09, 0.11, 0.8)
	var body := CapsuleMesh.new()
	body.radius = 0.24
	body.height = 1.55
	body.radial_segments = 6
	body.rings = 1
	var mesh := RedlineKit.build([[body, RedlineKit.at(0, 0.78, 0), coat], [ThemeKit.sphere(0.13, -1.0, 6), RedlineKit.at(0, 1.66, 0), Color(0.5, 0.36, 0.3, 0.8)],
		[RedlineKit.tube(0.62, 0.05, 0.28, 8), RedlineKit.at(0.1, 2.12, 0), Color(1, 1, 1, 0.35), 0.55]])
	var xf: Array[Transform3D] = []
	var tint := PackedColorArray()
	for k in 620:
		var i := rng.randi() % path.count()
		if not (t.in_piece(i, "canyon") or t.in_piece(i, "waterfront")) or t.covered_at(i):
			continue
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var p := edge(i, side, rng.randf_range(1.3, 4.4))
		if gap(p, 30.0) < 1.0:
			continue
		p.y = GROUND_Y if path.positions[i].y < 2.0 else path.positions[i].y - 0.3
		xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.9, 1.08)), p))
		tint.append(SIGN_COLORS[rng.randi() % 16].lerp(Color.WHITE, 0.45) if rng.randf() < 0.6 else Color(0.25, 0.25, 0.3))
	scatter("People", mesh, xf, 170.0, tint, [], true)

## Far expressways streaming with traffic, between the towers and out over the bay.
func _highways() -> void:
	var m := shader("traffic")
	for e: Array in [[Vector2(405, -760), Vector2(470, 760), 17.0], [Vector2(-760, -520), Vector2(760, -470), 21.0], [Vector2(-1500, 620), Vector2(-700, 640), 12.0], [Vector2(150, -760), Vector2(215, 200), 27.0]]:
		var a2: Vector2 = e[0] - def.plan_origin
		var b2: Vector2 = e[1] - def.plan_origin
		var a := Vector3(a2.x, e[2], a2.y)
		var b := Vector3(b2.x, e[2], b2.y)
		if e[2] < 25.0:
			_highway(a, b, m)

func _highway(a: Vector3, b: Vector3, m: ShaderMaterial) -> void:
	var len := a.distance_to(b)
	var xf := Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) * 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: Vector2 in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		st.set_uv(Vector2(q.y * len, q.x))
		st.add_vertex(Vector3((q.x - 0.5) * 17.0, 0.9, (0.5 - q.y) * len))
	add_mesh(st.commit(), m, "Traffic").transform = xf
	var parts: Array = [[RedlineKit.box(Vector3(19, 1.6, len)), RedlineKit.at(0, -0.2, 0), Color(0.2, 0.2, 0.24, 0.9)],
		[RedlineKit.box(Vector3(19.3, 0.12, len)), RedlineKit.at(0, -0.7, 0), Color(0.2, 0.45, 1.0, 0.5), 1.4]]
	for k in int(len / 48.0):
		parts.append([RedlineKit.box(Vector3(5, 34, 2.4)), RedlineKit.at(0, -18.0, (k + 0.5) * 48.0 - len * 0.5), Color(0.17, 0.17, 0.2, 0.9)])
	add_mesh(RedlineKit.build(parts), null, "Highway").transform = xf

const WHEEL_AT := Vector2(-668, 486)  ## plan: dead ahead at the end of the expressway
const WHEEL_R := 46.0
var _wheel_node: Node3D

## The harbour's big wheel, all lights, turning.
func _wheel() -> void:
	var c := WHEEL_AT - def.plan_origin
	_wheel_at(Vector3(c.x, GROUND_Y + WHEEL_R + 7.0, c.y), PI * 0.5 + 0.12)

func _wheel_at(hub: Vector3, yaw: float) -> void:
	_wheel_node = Node3D.new()
	_wheel_node.name = "Wheel"
	_wheel_node.transform = Transform3D(Basis(Vector3.UP, yaw), hub)
	root.add_child(_wheel_node)
	var unit := RedlineKit.box(Vector3.ONE)
	var parts: Array = []
	const N := 36
	for k in N:
		var a := TAU * k / N
		var b := TAU * (k + 1) / N
		var c1 := Color.from_hsv(fposmod(0.52 + 0.4 * absf(float(k) / N * 2.0 - 1.0), 1.0), 0.85, 1.0)
		c1.a = 0.3
		for z: float in [-1.4, 1.4]:
			parts.append([unit, RedlineKit.beam(Vector3(cos(a), sin(a), 0) * WHEEL_R + Vector3(0, 0, z), Vector3(cos(b), sin(b), 0) * WHEEL_R + Vector3(0, 0, z), 0.5), c1, 3.2])
		if k % 3 == 0:
			parts.append([unit, RedlineKit.beam(Vector3.ZERO, Vector3(cos(a), sin(a), 0) * WHEEL_R, 0.3), c1, 1.6])
		if k % 2 == 0:
			parts.append([ThemeKit.sphere(1.7, -1.0, 8), RedlineKit.at(cos(a) * (WHEEL_R + 1.5), sin(a) * (WHEEL_R + 1.5), 0), Color(0.85, 0.92, 1.0, 0.3), 1.2])
	add_mesh(RedlineKit.build(parts), null, "WheelRim", 0.0, false, _wheel_node)
	var legs: Array = []
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			legs.append([unit, RedlineKit.beam(Vector3(0, 0, z * 2.6), Vector3(x * 22.0, -WHEEL_R - 7.0, z * 7.0), 1.3), Color(0.5, 0.52, 0.6, 0.5), 0.12])
	add_mesh(RedlineKit.build(legs), null, "WheelLegs").transform = _wheel_node.transform
	when_live(_wheel_node, func() -> void: _wheel_node.create_tween().set_loops().tween_method(
		func(a: float) -> void: _wheel_node.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, a), 0.0, TAU, 90.0))
	for x in range(-1, 2):
		for z in range(-3, 4):
			_occ[Vector2i(floori((hub.x + x * 9.0) / OCC), floori((hub.z + z * 8.0) / OCC))] = true

func _beams() -> void:
	_beams_at([Vector2(170, 130), Vector2(-60, -230), Vector2(200, -300), Vector2(-250, 380)])

func _beams_at(spots: Array[Vector2]) -> void:
	var k := 0
	for q in spots:
		var cone := RedlineKit.tube(1.5, 14.0, 420.0, 12)
		cone.cap_top = false
		cone.cap_bottom = false
		var m := shader("beam", {"phase": k * 1.7, "tint": [Color(0.6, 0.75, 1.0), Color(1.0, 0.5, 0.8)][k % 2]})
		var mi := add_mesh(cone, m, "Beam%d" % k)
		mi.position = Vector3(q.x - def.plan_origin.x, 250.0, q.y - def.plan_origin.y)
		_halos.append(mi)
		k += 1

func _flush() -> void:
	var brick := RedlineKit.build([[RedlineKit.box(Vector3.ONE), Transform3D(), Color(1, 1, 1, 0.75)]])
	scatter("Relief", brick, _r_xf, 230.0, _r_col, [], false, false, 160.0)
	scatter("Buildings", _unit(), _b_xf, 1100.0, [], _b_data, false, sunlit, 300.0)
	scatter("TallSigns", _sign_mesh(true), _s_xf, 420.0, _s_col, _s_cell)
	scatter("Boards", _sign_mesh(false), _w_xf, 620.0, _w_col, _w_cell, false, false, 400.0)

## A unit panel with atlas UVs; `both` = readable from behind too.
func _sign_mesh(both: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for way: float in ([1.0, -1.0] if both else [1.0]):
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1)]:
			st.set_normal(Vector3(0, 0, way))
			st.set_uv(Vector2(q.x, 1.0 - q.y))
			st.add_vertex(Vector3((q.x - 0.5) * way, q.y - 0.5, 0.1 * way))
	var m := st.commit()
	m.surface_set_material(0, signs)
	return m

# ------------------------------------------------------------------ mist (Mist)

const MIST_GRID := 95.0  ## m
const MIST_NEAR := 420.0  ## m from the road

func tunnel_air() -> Color:
	return ((paint["rib_a"] as Color) + (paint["rib_b"] as Color)) * (0.2 if look.night and not sunlit else 0.3)

## Low mist on the water, seen from the bridge and the quay.
func _banks() -> void:
	var v := Mist.values()
	var xf: Array[Transform3D] = []
	for x in range(-14, 15):
		for z in range(-14, 15):
			var p := Vector3((x + rng.randf_range(-0.4, 0.4)) * MIST_GRID, WATER_Y, (z + rng.randf_range(-0.4, 0.4)) * MIST_GRID)
			var near := gap(p, MIST_NEAR)
			if not is_water(p) or near < BANK_CLEAR * 0.6 or near >= MIST_NEAR:
				continue
			var size := v.size_from.lerp(v.size_to, rng.randf())
			xf.append(Mist.place(p, Vector2(size.x, size.y * 0.6)))
	if not xf.is_empty():
		mist.append_array(spread("MistBank", Mist.card(Mist.bank_material(look, look.mist)), xf, 0.0))  # one draw for all of them
