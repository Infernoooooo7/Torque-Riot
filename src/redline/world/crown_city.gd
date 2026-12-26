extends "res://src/redline/world/neon_bay.gd"
## Crown City: the same builders as Neon Bay, in full sun. Boulevards of mirror glass and pale stone, a
## white cable-stayed bridge over the river, a sky road along the far bank, a park and a golden tunnel.

const WHITE := Color(0.86, 0.87, 0.88, 0.45)
const GOLD := Color(0.9, 0.62, 0.22, 0.3)
const PARK := Rect2(-660, -140, 330, 200)  ## plan
const LAWN_Y := GROUND_Y + 0.1
const WALK_HALF := 1.7  ## m, half a gravel path
const CROWN_AT := Vector2(-80, 150)  ## plan
const AWNINGS: Array[Color] = [Color(0.05, 0.12, 0.08), Color(0.24, 0.04, 0.04), Color(0.05, 0.07, 0.15), Color(0.55, 0.5, 0.42), Color(0.08, 0.08, 0.08)]
const RAIL_Z := 205.0  ## plan: the monorail's line
const RAIL_Y := 13.5
const LEAVES: Array[Color] = [Color(0.36, 0.56, 0.17), Color(0.44, 0.62, 0.2), Color(0.3, 0.5, 0.18), Color(0.52, 0.62, 0.2)]

var _t_xf: Array[Transform3D] = []
var _t_col := PackedColorArray()
var _lawn: Array[Transform3D] = []

func barrier(i: int, side: float) -> StringName:
	if t.in_piece(i, "tunnel"):
		return &"none"
	if t.in_piece(i, "bridge", 30.0) or t.in_piece(i, "low_bridge", 10.0) or t.in_piece(i, "deck"):
		return &"railing"
	if t.in_piece(i, "park"):
		return &"stone"
	var s := path.dists[i]
	return &"concrete" if s < 130.0 or s > path.length - 110.0 or side < 0.0 and fposmod(s, 300.0) < 160.0 else &"railing"

func night_glow() -> Color:
	return Color(0.16, 0.145, 0.14)

func chevron_color() -> Color:
	return Color(0.95, 0.97, 1.0, 0.4)

func probe_spots() -> PackedFloat32Array:
	var tun := def.piece("tunnel")
	return PackedFloat32Array([30.0, 330.0, 700.0, 1050.0, 2330.0, float(tun["from"]) + 95.0, path.length - 150.0])

func dress() -> void:
	paint.merge({"ground": Color(0.4, 0.4, 0.39, 0.9), "quay": Color(0.55, 0.52, 0.47, 0.9), "deck": Color(0.72, 0.73, 0.74, 1.0), "deck_line": Color(0.02, 0.2, 0.5, 0.0),
		"deck_glow": 0.0, "pier": Color(0.7, 0.71, 0.72, 0.85), "ledge_a": Color(0.5, 0.45, 0.37), "ledge_b": Color(0.6, 0.58, 0.54),
		"tile": Color(0.72, 0.7, 0.66, 0.2), "vault": Color(0.5, 0.48, 0.45, 0.5), "line_l": Color(1.0, 0.72, 0.36, 0.0), "line_r": Color(1.0, 0.72, 0.36, 0.0),
		"rib_a": Color(1.0, 0.93, 0.8), "rib_b": Color(1.0, 0.78, 0.45), "shell": Color(0.6, 0.6, 0.6, 1.0), "portal": Color(0.72, 0.69, 0.62, 0.6), "portal_line": Color(1.0, 0.75, 0.4, 0.3)}, true)
	core_at = Vector2(-60, 130)
	awnings = AWNINGS
	awning_dim = 0.0
	sunlit = true
	facade = shader("facade_day", {"noise_tex": SurfaceValues.NOISE, "night": float(look.night)})
	signs = shader("sign", {"atlas": load(ATLAS)})
	_grandstands()
	_crown()
	_monorail()
	_ground()
	_deck()
	_tunnel()
	_bridge()
	_low_bridge()
	_canyon()
	_city()
	_skyline()
	_park()
	_lamps()
	_skybridges()
	_boards([450.0, 1180.0, 1700.0, 2500.0, path.length - 190.0] as Array[float], 0)
	_people()
	_blimp()
	_flush()
	_flush_trees()

func is_water(p: Vector3) -> bool:
	var q := plan(p)
	return q.y < -152.0 + 8.0 * sin(q.x * 0.012) and q.y > -300.0 + 10.0 * sin(q.x * 0.009 + 1.0)

func _open_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(3400, 560)
	plane.subdivide_width = 6
	var water := shader("water", {"noise_tex": SurfaceValues.NOISE, "deep": Color(0.0, 0.08, 0.12), "shallow": Color(0.03, 0.22, 0.27),
		"ripple": 0.35, "scale": 0.03, "city": 0.5 * float(look.night)}.merged(water_light(Color(1.0, 0.9, 0.7), 3.0)))
	var river := add_mesh(plane, water, "River")
	river.position = Vector3(-def.plan_origin.x, WATER_Y, -225.0 - def.plan_origin.y)
	river.set_meta(FlatMirror.FLAT, WATER_Y)

func _free(xf: Transform3D, w: float, d: float) -> bool:
	return not PARK.has_point(plan(xf.origin)) and super(xf, w, d)

func stand_on(s: float, side: float, out: float) -> Vector3:
	var p := super(s, side, out)
	if p != Vector3.INF and not paved_at(p):
		p.y = LAWN_Y
		if to_walk(plan(p)) < WALK_HALF + 0.8:
			return Vector3.INF
	return p

func paved_at(p: Vector3) -> bool:
	return not PARK.has_point(plan(p))

func _unbuilt(i: int, _side: float) -> bool:
	return t.in_piece(i, "bridge", 40.0) or t.in_piece(i, "low_bridge", 24.0) or t.in_piece(i, "park", 12.0)

## By day a front gives the road its reflection and a banner, not neon.
func _street_light(i: int, side: float, s: float, w: float, main: bool) -> void:
	var tone := Color(0.62, 0.7, 0.78).lerp(Color(0.85, 0.78, 0.66), rng.randf())
	light.mirror(side, s, s + w, 4.0, rng.randf_range(24.0, 46.0), tone * 0.8)
	light.mirror(side, s + 1.0, s + w - 1.0, 0.0, 4.5, Color(0.22, 0.24, 0.26))
	if main and rng.randf() < 0.5:
		var p := edge(i, side, 3.4)
		var high := rng.randf_range(6.0, 9.0)
		p.y = path.positions[i].y + 8.0 + high * 0.5
		_tall(Transform3D(facing(i) * Basis.from_scale(Vector3(high * 0.25, high, 1.0)), p), rng.randi() % 16, 0.75, false)

# ------------------------------------------------------------------ landmarks

## The tower the city is named after: a twisting shaft of glass and white under a golden crown.
func _crown() -> void:
	var at := Vector3(CROWN_AT.x - def.plan_origin.x, GROUND_Y, CROWN_AT.y - def.plan_origin.y)
	for x in range(-4, 5):
		for z in range(-4, 5):
			_occ[Vector2i(floori(at.x / OCC) + x, floori(at.z / OCC) + z)] = true
	add_mesh(crown_mesh(), null, "CrownTower").position = at

static func crown_mesh() -> ArrayMesh:
	var parts: Array = [[RedlineKit.box(Vector3(74, 9, 74)), RedlineKit.at(0, 4.5, 0), Color(0.75, 0.71, 0.64, 0.7)], [RedlineKit.box(Vector3(78, 1.4, 78)), RedlineKit.at(0, 9.4, 0), WHITE]]
	const FLOORS_N := 52
	for k in FLOORS_N:
		var u := float(k) / FLOORS_N
		var w := lerpf(42.0, 24.0, pow(u, 1.2)) + 4.0 * sin(u * PI)
		var turn := Basis(Vector3.UP, u * 2.3)
		parts.append([RedlineKit.box(Vector3(w, 5.0, w)), RedlineKit.at(0, 12.0 + k * 5.6, 0, turn), Color(0.4, 0.58, 0.72, 0.07), 0.0, 0.92])
		parts.append([RedlineKit.box(Vector3(w + 1.3, 0.6, w + 1.3)), RedlineKit.at(0, 14.8 + k * 5.6, 0, turn), WHITE])
	var top := 12.0 + FLOORS_N * 5.6
	for k in 12:
		var a := TAU * k / 12.0
		var out := Vector3(cos(a), 0, sin(a))
		parts.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(out * 13.0 + Vector3.UP * (top - 3.0), out * 19.0 + Vector3.UP * (top + 26.0 + 8.0 * (k % 2)), 2.2), GOLD, 0.0, 0.95])
	parts.append([RedlineKit.tube(15.5, 15.5, 4.0, 24), RedlineKit.at(0, top + 2.0, 0), GOLD, 0.0, 0.95])
	parts.append([RedlineKit.tube(1.0, 0.3, 60.0, 8), RedlineKit.at(0, top + 28.0, 0), GOLD, 0.0, 0.95])
	return RedlineKit.build(parts)

## White pylons over the river, fans of stays down to the deck.
func _bridge() -> void:
	var sp := span(def.piece("bridge"))
	var n := sp.y - sp.x
	var unit := RedlineKit.box(Vector3.ONE)
	const HIGH := 66.0
	var stays: Array = []
	for u: float in [0.27, 0.73]:
		var i := sp.x + int(n * u)
		var k0 := posmod(i, path.count())
		var w := t.wall_line(k0) + 2.4
		var y0 := WATER_Y - 2.0 - path.positions[k0].y
		var parts: Array = []
		for side: float in [-1.0, 1.0]:
			parts.append([unit, RedlineKit.beam(Vector3(side * (w + 1.0), y0, 0), Vector3(side * w, 14.0, 0), 3.0), WHITE])
			parts.append([unit, RedlineKit.beam(Vector3(side * w, 14.0, 0), Vector3(side * 1.6, HIGH - 16.0, 0), 2.7), WHITE])
			parts.append([RedlineKit.box(Vector3(8.0, 5.0, 12.0)), RedlineKit.at(side * (w + 1.0), y0 + 3.0, 0), paint["pier"]])
		parts.append([RedlineKit.box(Vector3(5.2, 20.0, 3.0)), RedlineKit.at(0, HIGH - 8.0, 0), WHITE])
		parts.append([RedlineKit.box(Vector3(5.6, 1.6, 3.4)), RedlineKit.at(0, HIGH + 2.4, 0), GOLD, 0.0, 0.9])
		parts.append([RedlineKit.box(Vector3(w * 2.0, 2.0, 2.4)), RedlineKit.at(0, -2.2, 0), WHITE])
		add_mesh(RedlineKit.build(parts), null, "Pylon%d" % i, 0.0).transform = Transform3D(facing(k0), path.positions[k0])
		var head := path.positions[k0]
		for side: float in [-1.0, 1.0]:
			for way: float in [-1.0, 1.0]:
				for m in 9:
					var j := i + int(way * n * 0.26 * (m + 1.4) / 10.4)
					stays.append([unit, RedlineKit.beam(edge(j, side, 1.5, 0.2), head + Vector3.UP * (HIGH - 15.0 + m * 1.7) + path.right_at(k0) * side * 1.4, 0.16), Color(0.92, 0.92, 0.92, 0.4)])
	add_mesh(RedlineKit.build(stays), null, "Stays", 0.0)

## Stone arches carry the road back over the river.
func _low_bridge() -> void:
	var sp := span(def.piece("low_bridge"))
	var strip := RedlineStrip.new()
	var stone := Color(0.7, 0.64, 0.54, 1.0)
	for side: float in [-1.0, 1.0]:
		strip.sweep(path, sp.x - 8, sp.y + 8, 4, side, t.wall_line, [[0.4, 0.5, stone, 0.0], [1.4, 0.5, stone, 0.0], [1.4, 0.1, stone, 0.0], [1.0, 0.0, stone, 0.0], [1.0, -2.6, stone, 0.0], [-INF, -2.6, stone, 0.0]])
	add_mesh(strip.commit(), strip_mat, "LowBridge", 620.0)
	var pier := RedlineKit.build([[RedlineKit.box(Vector3(2.02, 9.0, 4.0)), RedlineKit.at(0, -5.5, 0), stone], [RedlineKit.box(Vector3(2.1, 0.8, 7.0)), RedlineKit.at(0, -2.4, 0), stone], [RedlineKit.box(Vector3(2.06, 0.9, 5.4)), RedlineKit.at(0, -3.2, 0), stone]])
	var xf: Array[Transform3D] = []
	for i in range(sp.x, sp.y + 1, 11):
		var k := posmod(i, path.count())
		xf.append(Transform3D(facing(k) * Basis.from_scale(Vector3(t.wall_line(k) + 1.0, 1, 1)), path.positions[k]))
	scatter("LowBridgePiers", pier, xf, 620.0)

## Glass walkways between the towers, over the boulevards.
func _skybridges() -> void:
	var k := 0
	for s: float in [235.0, 560.0, 830.0, 1060.0, path.length - 300.0]:
		var i := path.index_at(s)
		if t.covered_at(i) or _road_over(i):
			continue
		var w := t.wall_line(i) + 7.0
		var y := 15.0 + 4.0 * (k % 2)
		var parts: Array = [[RedlineKit.box(Vector3(w * 2.0, 3.4, 4.4)), RedlineKit.at(0, y + 2.4, 0), Color(0.42, 0.6, 0.7, 0.08), 0.0, 0.9],
			[RedlineKit.box(Vector3(w * 2.0, 0.7, 5.2)), RedlineKit.at(0, y + 0.4, 0), WHITE], [RedlineKit.box(Vector3(w * 2.0, 0.5, 5.2)), RedlineKit.at(0, y + 4.3, 0), WHITE]]
		for m in 9:
			var x := (m / 8.0 - 0.5) * w * 2.0
			parts.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(x, y + 0.6, 2.3), Vector3(x + w * 0.25 * (1.0 if m % 2 == 0 else -1.0), y + 4.2, 2.3), 0.26), WHITE])
		add_mesh(RedlineKit.build(parts), null, "Skybridge%d" % k, 700.0).transform = Transform3D(facing(i), path.positions[i])
		light.shade(s - 2.6, s + 2.6, 0.5, 2.5)
		k += 1

func _monorail() -> void:
	var z := RAIL_Z - def.plan_origin.y
	for x in range(-int(CITY_HALF / OCC), int(CITY_HALF / OCC)):
		for d in range(-1, 2):
			_occ[Vector2i(x, floori(z / OCC) + d)] = true
	var parts: Array = [[RedlineKit.box(Vector3(CITY_HALF * 2.0, 1.5, 1.6)), RedlineKit.at(0, RAIL_Y, z), Color(0.75, 0.75, 0.76, 0.8)]]
	for x in range(-int(CITY_HALF), int(CITY_HALF), 40):
		var foot := Vector3(x, GROUND_Y, z)
		if gap(foot, 60.0) > 3.0:
			parts.append([RedlineKit.tube(1.1, 0.8, RAIL_Y, 8), RedlineKit.at(x, RAIL_Y * 0.5, z), paint["pier"]])
	add_mesh(RedlineKit.build(parts), null, "Monorail")
	var cars: Array = []
	for k in 5:
		cars.append([RedlineKit.box(Vector3(15.4, 3.4, 3.2)), RedlineKit.at(-k * 16.0, 2.6, 0), WHITE])
		cars.append([RedlineKit.box(Vector3(14.0, 1.2, 3.3)), RedlineKit.at(-k * 16.0, 3.0, 0), Color(0.06, 0.09, 0.12, 0.1), 0.0, 0.5])
		cars.append([RedlineKit.box(Vector3(15.4, 0.3, 3.32)), RedlineKit.at(-k * 16.0, 1.7, 0), GOLD])
	var train := add_mesh(RedlineKit.build(cars), null, "MonorailTrain")
	when_live(train, func() -> void: train.create_tween().set_loops().tween_property(train, "position", Vector3(CITY_HALF + 90.0, RAIL_Y, z), 46.0).from(Vector3(-CITY_HALF, RAIL_Y, z)))

func _blimp() -> void:
	var hull := ThemeKit.sphere(1.0, -1.0, 18)
	var parts: Array = [[hull, Transform3D(Basis.from_scale(Vector3(26, 7.5, 7.5)), Vector3.ZERO), WHITE], [hull, Transform3D(Basis.from_scale(Vector3(26.1, 2.0, 7.65)), Vector3.ZERO), Color(0.02, 0.2, 0.5, 0.4)],
		[RedlineKit.box(Vector3(9, 2.4, 2.6)), RedlineKit.at(2, -8.0, 0), Color(0.2, 0.22, 0.26, 0.4)]]
	for e: Array in [[Vector3(-23, 0, 5), Vector3(9, 0.4, 7)], [Vector3(-23, 0, -5), Vector3(9, 0.4, 7)], [Vector3(-23, 5, 0), Vector3(9, 7, 0.4)], [Vector3(-23, -5, 0), Vector3(9, 7, 0.4)]]:
		parts.append([RedlineKit.box(e[1]), RedlineKit.at(e[0].x, e[0].y, e[0].z), GOLD])
	var pivot := Node3D.new()
	pivot.name = "BlimpPath"
	pivot.position = Vector3(60, 170, 40)
	root.add_child(pivot)
	add_mesh(RedlineKit.build(parts), null, "Blimp", 0.0, false, pivot).transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, 330))
	when_live(pivot, func() -> void: pivot.create_tween().set_loops().tween_property(pivot, "rotation:y", -TAU, 240.0).as_relative())

# ------------------------------------------------------------------ green

func _leafy(p: Vector3, scale: float) -> void:
	_t_xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(scale, scale * rng.randf_range(1.0, 1.2), scale)), p))
	_t_col.append(LEAVES[rng.randi() % 4] * rng.randf_range(0.85, 1.15))

func _park() -> void:
	var o := def.plan_origin
	var mid := PARK.get_center() - o
	var green := {"ground_tex": load("res://assets/textures/aerial_grass_rock/aerial_grass_rock_albedo.jpg"), "noise_tex": SurfaceValues.NOISE,
		"ground_a": Color(0.72, 0.84, 0.5), "ground_b": Color(0.56, 0.7, 0.4), "ground_gain": 1.2}
	var mown := shader("lawn", green.merged({"plan_origin": o, "path_half": WALK_HALF}))
	storm_mats.append(mown)
	var lawn := PlaneMesh.new()
	lawn.size = PARK.size
	add_mesh(lawn, mown, "Lawn").position = Vector3(mid.x, LAWN_Y, mid.y)
	_lawn_blades(green)
	for k in 520:
		var q := PARK.position - o + Vector2(rng.randf(), rng.randf()) * PARK.size
		var p := Vector3(q.x, GROUND_Y, q.y)
		var near := gap(p, 60.0)
		if near < 4.0 or is_water(p) or near > 7.0 and rng.randf() < 0.35:
			continue
		if to_walk(q + o) < WALK_HALF + 1.2:
			continue
		_leafy(p, rng.randf_range(0.9, 1.6))

## m from a place (plan) to the middle of the nearest gravel path; lawn.gdshader draws the same curves.
static func to_walk(p: Vector2) -> float:
	var a := 24.0 * sin(p.x * 0.022) + 9.0 * sin(p.x * 0.051 + 1.0) - 40.0
	var b := 30.0 * sin(p.y * 0.026 + 2.0) - 495.0
	return minf(absf(p.y - a) * 0.88, absf(p.x - b) * 0.84)

## Real blades where the lawn comes up to the wall.
func _lawn_blades(green: Dictionary) -> void:
	var mat := shader("grass", green.merged({"tip": Color(0.95, 1.0, 0.62), "tip_gain": 1.7}))
	storm_mats.append(mat)
	var mesh := RedlineOpenWorld.clump(rng)
	mesh.surface_set_material(0, mat)
	var xf: Array[Transform3D] = []
	var s := 0.0
	while s < path.length:
		var i := path.index_at(s)
		s += RedlineOpenWorld.GRASS_STEP
		if not PARK.has_point(plan(path.positions[i])):
			continue
		for side: float in [-1.0, 1.0]:
			for row in RedlineOpenWorld.GRASS_ROWS:
				var p := edge(i, side, row + rng.randf_range(0.4, 1.2))
				p.y = LAWN_Y
				if not PARK.has_point(plan(p)) or gap(p, 20.0) < 1.5 or to_walk(plan(p)) < WALK_HALF + 1.5:
					continue
				xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(1.0, rng.randf_range(0.14, 0.26), 1.0)), p))
	scatter("Grass", mesh, xf, RedlineOpenWorld.GRASS_FAR, [], [], true, false, RedlineOpenWorld.GRASS_CELL)
	for n in root.find_children("Grass_*", "MultiMeshInstance3D", true, false):
		_grass.append(n)

func _lamps() -> void:
	var lamp := RedlineKit.build([[RedlineKit.tube(0.13, 0.07, 8.6, 6), RedlineKit.at(0, 4.3, 0), WHITE], [RedlineKit.box(Vector3(2.6, 0.1, 0.16)), RedlineKit.at(-1.2, 8.6, 0), WHITE], [RedlineKit.box(Vector3(1.2, 0.09, 0.34)), RedlineKit.at(-2.3, 8.55, 0), Color(1.0, 0.9, 0.72, 0.3), 6.0 if look.night else 0.0],
		[RedlineKit.box(Vector3(0.04, 2.2, 0.9)), RedlineKit.at(0.05, 5.6, 0.6), Color(0.02, 0.2, 0.5, 0.8)]])
	var xf: Array[Transform3D] = []
	var s := 8.0
	var k := 0
	while s < path.length - 4.0:
		var i := path.index_at(s)
		var side := 1.0 if k % 2 == 0 else -1.0
		s += 12.5
		k += 1
		if t.in_piece(i, "tunnel", 8.0) or t.in_piece(i, "bridge", 6.0):
			continue
		if k % 3 == 0:
			xf.append(Transform3D(facing(i) * Basis(Vector3.UP, 0.0 if side > 0.0 else PI), edge(i, side, 0.75)))
			if look.night:
				lamp_glow(i, side, 0.75 - 2.3, 8.5)
		elif path.positions[i].y < 1.5 and not t.in_piece(i, "low_bridge", 14.0):  # an avenue of planes
			var p := edge(i, side, 2.3)
			p.y = GROUND_Y
			var stand := side > 0.0 and path.dists[i] < 100.0 or side < 0.0 and path.dists[i] > path.length - 70.0
			if not stand and gap(p, 30.0) > 1.5 and not is_water(p):
				_leafy(p, rng.randf_range(0.72, 0.95))
				light.dim(path.dists[i], 0.5 + side * 0.36, 4.5, 0.3, 0.4)
	scatter("Lamps", lamp, xf, 420.0)

func _flush_trees() -> void:
	var m := RedlineOpenWorld.card_mesh("cherry", 2)
	var mat := shader("tree", {"atlas": load("res://assets/textures/redline/cherry.png"), "noise_tex": SurfaceValues.NOISE, "gain": 1.0, "glow_through": 0.5})
	storm_mats.append(mat)
	m.surface_set_material(0, mat)
	scatter("Trees", m, _t_xf, 460.0, _t_col, [], true)

func _people() -> void:
	var mesh := person()
	var xf: Array[Transform3D] = []
	var tint := PackedColorArray()
	for k in 700:
		var i := rng.randi() % path.count()
		if t.covered_at(i) or path.positions[i].y > 1.5:
			continue
		var p := edge(i, 1.0 if k % 2 == 0 else -1.0, rng.randf_range(1.3, 4.4))
		if gap(p, 30.0) < 1.0 or is_water(p):
			continue
		p.y = GROUND_Y
		xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.9, 1.08)), p))
		tint.append(Color.from_hsv(rng.randf(), rng.randf_range(0.1, 0.7), rng.randf_range(0.15, 0.8)))
	scatter("People", mesh, xf, 170.0, tint, [], true)

## Someone out for a walk; the instance colour is the shirt.
static func person() -> ArrayMesh:
	var skin := Color(0.62, 0.44, 0.34, 0.8)
	var parts: Array = [[RedlineKit.tube(0.2, 0.25, 0.62, 7), RedlineKit.at(0, 1.16, 0, Basis.from_scale(Vector3(1, 1, 0.62))), Color(1, 1, 1, 0.9)],
		[ThemeKit.sphere(0.125, -1.0, 7), RedlineKit.at(0, 1.66, 0), skin, 1.0], [ThemeKit.sphere(0.135, -1.0, 7), RedlineKit.at(0, 1.7, 0.025), Color(0.06, 0.045, 0.04, 0.9), 2.0]]
	for x: float in [-1.0, 1.0]:
		parts.append([RedlineKit.tube(0.075, 0.095, 0.88, 5), RedlineKit.at(x * 0.1, 0.44, x * 0.09, Basis(Vector3.RIGHT, x * 0.2)), Color(0.09, 0.1, 0.14, 0.9)])
		parts.append([RedlineKit.tube(0.05, 0.06, 0.6, 5), RedlineKit.at(x * 0.28, 1.14, -x * 0.07, Basis(Vector3.RIGHT, -x * 0.25)), Color(0.9, 0.9, 0.9, 0.9)])
	return RedlineKit.build(parts, SoftLight.people({"bob_height": 0.0}))
