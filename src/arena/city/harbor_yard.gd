extends "res://src/redline/world/neon_bay.gd"
## What stands round the Harbor Yard (2.1), with REDLINE's builders: the lit city across the water, stacks
## of boxes and warehouses on the land side, ships at the quay, and the wet ground that mirrors them.
## The yard's own parts (boxes, cranes, towers, fog, markings) are HarborDressing's.

const LAND := 260.0  ## m of docks round the yard
const FAR_SHORE := 230.0  ## m of water in front of the city
const STACKS := 330  ## boxes on the land side
const BOX := Vector3(6.1, 2.6, 2.44)
const PAINTS: Array[Color] = [Color(0.4, 0.07, 0.04), Color(0.04, 0.15, 0.3), Color(0.05, 0.22, 0.12), Color(0.45, 0.26, 0.04), Color(0.3, 0.31, 0.33), Color(0.32, 0.05, 0.16), Color(0.05, 0.25, 0.28)]
const SODIUM := Color(1.0, 0.56, 0.2)
const WORK := Color(0.75, 0.9, 1.0)  ## the cranes' lamps

var yard: YardFrame

func raise(frame: YardFrame) -> Dictionary:
	yard = frame
	facade = shader("facade", {"window_gain": 0.9, "accent_gain": 0.7})
	signs = shader("sign", {"atlas": load(ATLAS), "gain": 1.5})
	for m: ShaderMaterial in [facade, signs]:
		yard.power(m)
	yard.lay_ground("asphalt_track", {})
	yard.fill(Color(0.07, 0.085, 0.12))
	_land_and_water()
	_city()
	_docks()
	_sheds()
	_ships()
	_lights()
	_flush()
	return yard.finish()

func gap(p: Vector3, reach: float = 80.0, _over: float = INF) -> float:
	return yard.gap(p, reach)

func is_water(p: Vector3) -> bool:
	return p.z < -yard.half - 7.0

func _land_and_water() -> void:
	var h := yard.half
	var v := PackedVector3Array()
	var c := PackedColorArray()
	for q: Array in [[Vector3(-LAND - h, 0, -h - 1.0), Vector3(LAND + h, 0, LAND + h)]]:
		var a: Vector3 = q[0]
		var b: Vector3 = q[1]
		for e: Vector3 in [a, Vector3(b.x, 0, a.z), b, a, b, Vector3(a.x, 0, b.z)]:
			v.append(e + Vector3.UP * -0.14)
			c.append(Color(0.05, 0.053, 0.06, 0.4))
	add_mesh(_plain(v, c), RedlineKit.material(), "Docks")
	var plane := PlaneMesh.new()
	plane.size = Vector2(2600, 1500)
	add_mesh(plane, shader("water", {"noise_tex": RedlineWorld.noise_texture(), "city": 1.0, "ripple": 0.3}), "Water").position = Vector3(0, -1.6, -h - 757.0)

func _city() -> void:
	var z0 := -yard.half - FAR_SHORE
	for row in 3:
		var x := -520.0
		while x < 520.0:
			var w := rng.randf_range(18.0, 34.0)
			var core := exp(-pow((x - 60.0) / 190.0, 2.0))
			var h := rng.randf_range(20.0, 46.0) * (1.0 + row * 0.35) + core * rng.randf_range(20.0, 85.0)
			_tower(Transform3D(Basis(), Vector3(x + w * 0.5, -1.0, z0 - row * 42.0 - rng.randf_range(0, 14))), w, rng.randf_range(16.0, 26.0), h, rng.randf_range(0.3, 0.6))
			if row == 0 and rng.randf() < 0.45:
				var cell := rng.randi() % 8
				var bh := rng.randf_range(7.0, 11.0)
				var at := Vector3(x + w * 0.5, minf(h * 0.7, 30.0), z0 + 15.0)
				_wide(Transform3D(Basis.from_scale(Vector3(bh * 2.0, bh, 1)), at), cell, 1.1)
				yard.mirror(Vector3(at.x * 0.24, 0, -yard.half - 6.0), 6.0, 5.0, 11.0, BOARD_COLORS[cell] * 0.7)
			x += w + rng.randf_range(1.0, 9.0)
	for k in 26:  # the lit city, as the wet ground sees it
		var x := lerpf(-yard.half, yard.half, (k + 0.5) / 26.0)
		yard.mirror(Vector3(x, 0, -yard.half - 6.0), 5.0, 2.5, rng.randf_range(5.0, 13.0), (Color(0.4, 0.3, 0.2) if k % 3 != 0 else Color(0.18, 0.3, 0.42)) * rng.randf_range(0.5, 1.1))

func _docks() -> void:
	var box := RedlineKit.build(_box_parts())
	var xf: Array[Transform3D] = []
	var col := PackedColorArray()
	for run: Array[Transform3D] in yard.fronts:
		if yard.track == null and run[0].basis.z.z < -0.5:
			continue
		var k := 2
		while k < run.size() and xf.size() < STACKS:
			var f := run[k]
			k += 4 if rng.randf() < 0.86 else 8
			for row in (3 if yard.track == null else 1):
				var p := f.origin + f.basis.z * (5.0 + row * 3.0)
				if is_water(p) or yard.gap(p, 20.0) < 3.0:
					continue
				var high := rng.randi_range(1, 3 + row) if yard.track == null else rng.randi_range(1, 2)
				for y in high:
					var c: Color = PAINTS[rng.randi() % PAINTS.size()]
					xf.append(Transform3D(f.basis, Vector3(p.x, y * BOX.y + BOX.y * 0.5 - 0.1, p.z)))
					col.append(c * rng.randf_range(0.75, 1.2))
				if row == 0:
					var c: Color = PAINTS[rng.randi() % PAINTS.size()]
					yard.mirror(f.origin, BOX.x, 1.0, high * BOX.y, c * 0.5)
	scatter("DockBoxes", box, xf, 420.0, col)

## A freight box with ribs and door bars, for the stacks nobody drives into.
static func _box_parts() -> Array:
	var white := Color(1, 1, 1, 0.6)
	var parts: Array = [[RedlineKit.box(BOX * Vector3(0.985, 0.97, 0.96)), Transform3D(), white, 0.0, 0.3]]
	for z: float in [-1.0, 1.0]:
		for k in 7:
			parts.append([RedlineKit.box(Vector3(0.34, BOX.y * 0.9, 0.06)), RedlineKit.at(-2.55 + k * 0.85, 0, z * BOX.z * 0.49), Color(0.72, 0.72, 0.72, 0.6), 0.0, 0.3])
	return parts

func _sheds() -> void:
	var h := yard.half
	var spots: Array = [[Vector3(-h * 0.45, 0, h + 34.0), PI], [Vector3(h * 0.55, 0, h + 34.0), PI], [Vector3(h + 36.0, 0, h * 0.15), -PI * 0.5], [Vector3(-h - 36.0, 0, h * 0.1), PI * 0.5]]
	var wall := Color(0.13, 0.14, 0.16, 0.7)
	var parts: Array = [[RedlineKit.box(Vector3(46, 13, 22)), RedlineKit.at(0, 6.4, 0), wall, 0.0, 0.3], [RedlineKit.box(Vector3(47, 0.6, 23)), RedlineKit.at(0, 13.1, 0), Color(0.2, 0.21, 0.24, 0.6), 0.0, 0.4]]
	for k in 5:
		var x := -18.0 + k * 9.0
		parts.append([RedlineKit.box(Vector3(6.4, 5.6, 0.2)), RedlineKit.at(x, 2.7, 11.05), Color(1.0, 0.62, 0.3, 0.4) if k % 2 == 0 else Color(0.09, 0.1, 0.11, 0.6), 1.3 if k % 2 == 0 else 0.0])
		parts.append([RedlineKit.box(Vector3(7.2, 0.3, 2.4)), RedlineKit.at(x, 6.2, 12.2), Color(0.3, 0.31, 0.34, 0.5), 0.0, 0.5])
		parts.append([RedlineKit.box(Vector3(5.0, 1.0, 0.1)), RedlineKit.at(x, 10.6, 11.05), Color(0.55, 0.75, 1.0, 0.3), 0.8])
	parts.append([RedlineKit.box(Vector3(47, 0.14, 0.14)), RedlineKit.at(0, 12.6, 11.6), Color(1.0, 0.55, 0.2, 0.3), 3.0])
	var xf: Array[Transform3D] = []
	for s: Array in spots:
		var at: Vector3 = s[0]
		var b := Basis(Vector3.UP, float(s[1]))
		xf.append(Transform3D(b, at))
		var cell := xf.size() * 2 % 8
		_wide(Transform3D(b * Basis.from_scale(Vector3(11.0, 5.5, 1)), at + b * Vector3(0, 16.4, 8.0)), cell, 1.0)
		yard.mirror(at, 22.0, 12.0, 17.0, BOARD_COLORS[cell] * 0.8)
	scatter("Sheds", RedlineKit.build(parts), xf, 0.0)

## Two freighters alongside, past the cranes.
func _ships() -> void:
	var hull := Color(0.16, 0.045, 0.04, 0.6)
	var white := Color(0.5, 0.52, 0.55, 0.6)
	var prow := PrismMesh.new()
	prow.size = Vector3(17.0, 13.0, 11.0)
	var parts: Array = [[RedlineKit.box(Vector3(104, 11, 17)), RedlineKit.at(0, 2.5, 0), hull], [prow, Transform3D(Basis(Vector3.BACK, -PI * 0.5) * Basis(Vector3.UP, PI * 0.5), Vector3(58.4, 2.5, 0)), hull],
		[RedlineKit.box(Vector3(105, 0.5, 17.4)), RedlineKit.at(0, 8.0, 0), Color(0.6, 0.6, 0.62, 0.6)], [RedlineKit.box(Vector3(11, 17, 15)), RedlineKit.at(-43, 16, 0), white], [RedlineKit.box(Vector3(5, 7, 5)), RedlineKit.at(-50, 21, 0), Color(0.35, 0.05, 0.03, 0.6)]]
	for k in 4:
		parts.append([RedlineKit.box(Vector3(11.2, 0.9, 13.0)), RedlineKit.at(-43, 12.0 + k * 3.6, 0), Color(1.0, 0.82, 0.55, 0.3), 1.6])
		parts.append([RedlineKit.box(Vector3(9.0, 0.9, 15.2)), RedlineKit.at(-43, 12.0 + k * 3.6, 0), Color(1.0, 0.82, 0.55, 0.3), 1.6])
	for x in 11:
		for y in 2 + (x * 7) % 3:
			parts.append([RedlineKit.box(Vector3(6.0, 2.5, 14.0)), RedlineKit.at(-30.0 + x * 7.2, 9.6 + y * 2.6, 0), Color(PAINTS[(x * 3 + y * 2) % 7], 0.6)])
	var ship := RedlineKit.build(parts)
	var z := -yard.half - 40.0
	for k in 2:
		add_mesh(ship, null, "Freighter%d" % k).transform = Transform3D(Basis(Vector3.UP, 0.02), Vector3(-84.0 + k * 150.0, -1.4, z - k * 5.0))
		yard.mirror(Vector3(-yard.half * 0.7 + k * yard.half, 0, -yard.half - 6.0), 14.0, 3.0, 8.0, Color(0.6, 0.45, 0.28))

func _lights() -> void:
	var h := yard.half
	var lamps: Array[Transform3D] = []
	for x: float in HarborLife.CRANE_X:  # work lights under the booms
		for z: float in [-h - 14.0, -h - 26.0]:
			var p := Vector3(x, 19.5, z)
			lamps.append(Transform3D(Basis(), p))
			halo(p, 9.0, 9.0, WORK * 0.55)
		if absf(x) < h:
			yard.pool(Vector3(x, 0, -h + 4.0), 26.0, WORK * 0.6)
			yard.mirror(Vector3(x, 0, -h - 6.0), 2.4, 13.0, 21.0, WORK * 2.0)
	scatter("WorkLamps", RedlineKit.build([[RedlineKit.box(Vector3(1.6, 0.3, 0.8)), Transform3D(), Color(0.8, 0.92, 1.0, 0.3), 6.0]]), lamps, 0.0)
	for corner: Vector3 in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
		var base := corner * (h - 6.0)
		halo(base + Vector3.UP * 12.4, 13.0, 13.0, SODIUM * 0.8)
		yard.pool(base * 0.72, 40.0, SODIUM * 0.62)
		for side: Vector3 in [Vector3(corner.x, 0, corner.z * 0.86), Vector3(corner.x * 0.86, 0, corner.z)]:
			yard.mirror(side * (h + 6.0), 3.0, 10.0, 15.0, SODIUM * 2.4)
