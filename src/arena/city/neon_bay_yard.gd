extends "res://src/redline/world/neon_bay.gd"
## Neon Bay round a RIOT arena (2.1): the same towers, signs, holograms, water and big wheel REDLINE
## drives through, standing on the edge of a street crossing (or along a circuit's barriers).

const NEON := preload("res://src/arena/themes/neon.gd")
const PAVEMENT := 2.6  ## m between the wall and the fronts
const TOWN := 430.0  ## m the blocks behind reach
const BLOCK := 46.0
const QUAY := 14.0  ## m of land beyond the wall before the harbour
const BOARD := Vector2(3.6, 1.8)  ## m: the lit boards along the walls
const BOARD_EVERY := 9.0
const KIOSK_FACE := Vector2(5.0, 2.1)

var yard: YardFrame

func raise(frame: YardFrame) -> Dictionary:
	yard = frame
	facade = shader("facade", {"window_gain": 1.0, "accent_gain": 1.0})
	signs = shader("sign", {"atlas": load(ATLAS), "gain": 1.7})
	for m: ShaderMaterial in [facade, signs]:
		yard.power(m)
	yard.lay_ground("asphalt_track", {"marks": 1, "paint_a": Color(0.72, 0.74, 0.78), "paint_b": Color(0.9, 0.55, 0.08)})
	yard.fill(Color(0.16, 0.1, 0.2))
	for p in yard.taken():
		_occ[Vector2i(floori(p.x / OCC), floori(p.z / OCC))] = true
	_ground()
	_landmarks()
	_fronts()
	_blocks()
	_skyline()
	_walls()
	_kiosks()
	_masts()
	_beams_at([Vector2(210, 130), Vector2(-60, -260), Vector2(200, -300), Vector2(-90, 330)])
	_flush()
	NEON._city_rain(yard.arena)
	Audio.play_ambience(SfxSynth.ambience())
	return yard.finish()

func gap(p: Vector3, reach: float = 80.0, _over: float = INF) -> float:
	return yard.gap(p, reach)

func is_water(p: Vector3) -> bool:
	return p.x < -(yard.half + QUAY)

## The harbour side of the yard (its wall is a railing; nothing is built there).
func _open_side(z_axis: Vector3) -> bool:
	return yard.track == null and z_axis.x < -0.5

func _landmarks() -> void:
	var h := yard.half
	_wheel_at(Vector3(-h - 120.0, WHEEL_R + 4.0, h * 0.75), 0.95)
	var cars := shader("traffic", {"gain": 2.2})
	yard.power(cars)
	_highway(Vector3(-h - 260.0, 19.0, h + 44.0), Vector3(TOWN, 19.0, h + 62.0), cars)
	for x in range(int(-h - 260.0), int(TOWN), int(OCC)):
		for dz in range(-2, 3):
			var z := lerpf(h + 44.0, h + 62.0, inverse_lerp(-h - 260.0, TOWN, x)) + dz * 6.0
			_occ[Vector2i(floori(x / OCC), floori(z / OCC))] = true
	var k := 0
	for e: Array in [[Vector3(6.0, 33.0, h + 10.0), PI, 0], [Vector3(h + 9.0, 37.0, -14.0), -PI * 0.5, 2], [Vector3(-10.0, 35.0, -h - 9.0), 0.0, 5]]:
		var cell: int = e[2]
		var m := shader("holo", {"gain": 0.8, "atlas": load(ATLAS), "cell": Vector4((cell % 2) * 0.25, (cell / 2) * 0.25, 0.25, 0.25)})
		yard.power(m)
		var q := QuadMesh.new()
		q.size = Vector2(30, 15)
		add_mesh(q, m, "Hologram%d" % k).transform = Transform3D(Basis(Vector3.UP, float(e[1])), e[0])
		yard.mirror(e[0], 26.0, 26.0, 40.0, BOARD_COLORS[cell] * 0.7)
		k += 1

## Towers shoulder to shoulder behind the walls, signs over the pavement.
func _fronts() -> void:
	for run: Array[Transform3D] in yard.fronts:
		var k := 0
		while k < run.size():
			var f := run[k]
			if _open_side(f.basis.z):
				break
			var w := rng.randf_range(17.0, 27.0)
			var d := rng.randf_range(16.0, 24.0)
			var mid := run[mini(run.size() - 1, k + int(w * 0.5 / YardFrame.STEP))]
			var xf := Transform3D(mid.basis, mid.origin + mid.basis.z * (PAVEMENT + 1.0 + d * 0.5) + Vector3.UP * GROUND_Y)
			if not _free(xf, w, d):
				k += 3
				continue
			var h := rng.randf_range(30.0, 74.0) * (1.6 if rng.randf() < 0.2 else 1.0)
			_claim(xf, w, d)
			var kind := _tower(xf, w, d, h, rng.randf_range(0.3, 0.75), true)
			_relief(xf, w, d, kind, xf * Vector3(0, 0, -d))
			_dress_front(mid, w)
			k += int((w + rng.randf_range(0.6, 3.5)) / YardFrame.STEP) + 1

func _dress_front(f: Transform3D, w: float) -> void:
	var warm := Color(1.0, 0.6, 0.32) * rng.randf_range(0.14, 0.4)
	yard.mirror(f.origin, w, 0.0, 5.0, warm + Color(0.08, 0.05, 0.12))
	yard.mirror(f.origin, w - 2.0, 5.5, rng.randf_range(20.0, 40.0), Color(0.09, 0.085, 0.1))
	for s in rng.randi_range(1, 2):
		var cell := rng.randi() % 16
		var h := rng.randf_range(7.5, 12.5)
		var at := f.origin + f.basis.x * rng.randf_range(-0.42, 0.42) * w + f.basis.z * 1.4
		at.y = rng.randf_range(4.5, 9.0) + h * 0.5
		_tall(Transform3D(f.basis * Basis(Vector3.UP, rng.randf_range(0.35, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0)) * Basis.from_scale(Vector3(h * 0.25, h, 1.0)), at), cell, rng.randf_range(0.85, 1.25), rng.randf() < 0.07)
		var c := SIGN_COLORS[cell]
		halo(at, 9.0, h * 1.9, c * 0.5)
		yard.pool(at - f.basis.z * 7.0, 15.0, c * 0.5)
		yard.mirror(at, 3.0, at.y - h * 0.5, at.y + h * 0.5, c * 1.5)
	if rng.randf() < 0.6:  # a big board flat on the front
		var h := rng.randf_range(6.0, 8.5)
		var cell := rng.randi() % 8
		var at := f.origin + f.basis.z * (PAVEMENT + 0.2)
		at.y = rng.randf_range(17.0, 25.0)
		_wide(Transform3D(f.basis * Basis(Vector3.UP, PI) * Basis.from_scale(Vector3(h * 2.0, h, 1)), at), cell, 0.95)
		yard.mirror(at, h * 2.0, at.y - h * 0.5, at.y + h * 0.5, BOARD_COLORS[cell] * 0.8)
		yard.pool(at - f.basis.z * 14.0, 22.0, BOARD_COLORS[cell] * 0.25)

## The blocks behind: a jittered grid, tallest inland.
func _blocks() -> void:
	var n := int(TOWN * 2.0 / BLOCK)
	for x in n:
		for z in n:
			var p := Vector3((x + 0.5 - n * 0.5) * BLOCK + rng.randf_range(-6, 6), GROUND_Y, (z + 0.5 - n * 0.5) * BLOCK + rng.randf_range(-6, 6))
			if yard.gap(p, 60.0) < 24.0 or yard.beyond(p) > 170.0 and rng.randf() < 0.45:
				continue
			var w := rng.randf_range(20.0, 34.0)
			var d := rng.randf_range(20.0, 34.0)
			var xf := Transform3D(Basis(Vector3.UP, 0.04 * rng.randf_range(-1, 1)), p)
			if not _free(xf, w, d):
				continue
			_claim(xf, w, d)
			var core := exp(-(Vector2(p.x, p.z) - Vector2(yard.half + 90.0, yard.half * 0.6)).length_squared() / 40000.0)
			_tower(xf, w, d, rng.randf_range(40.0, 90.0) + core * rng.randf_range(30.0, 130.0), rng.randf_range(0.25, 0.65))

## Dark panels with a line of light on top and lit boards along them; a glass-and-steel rail to the harbour.
func _walls() -> void:
	ThemeKit.reskin(yard.arena, "Wall", ThemeKit.pbr("concrete_block_wall", 0.35, Color(0.3, 0.3, 0.36), 0.7))
	ThemeKit.reskin(yard.arena, "Ramp", ThemeKit.pbr("rusty_metal_02", 0.5, Color(0.35, 0.38, 0.45), 0.5))
	yard.power_list(NEON._wall_neon(yard.arena))
	if yard.track == null:
		for b in ThemeKit.bodies(yard.arena, "Wall"):
			if _open_side(b.position.normalized()):
				YardFrame.dress_body(b, _rail(yard.half * 2.0 + 2.0, ThemeKit.hide_box(b).y), "HarbourRail")
	var in_by := (YardFrame.WALL if yard.track == null else RaceTrack.BARRIER_THICKNESS) + 0.12
	var top := yard.arena.wall_height if yard.track == null else yard.track.track_def.barrier_height
	var size := BOARD * minf(1.0, (top - 0.3) / BOARD.y)
	for run: Array[Transform3D] in yard.fronts:
		if _open_side(run[0].basis.z):
			continue
		var from := 0 if yard.track != null else int((YardFrame.OVERHANG + 6.0) / YardFrame.STEP)
		for k in range(from, run.size() - from, int(BOARD_EVERY / YardFrame.STEP)):
			var f := run[k]
			var cell := rng.randi() % 8
			var at := f.origin - f.basis.z * in_by + Vector3.UP * (size.y * 0.5 + 0.12)
			_wide(Transform3D(f.basis * Basis(Vector3.UP, PI) * Basis.from_scale(Vector3(size.x, size.y, 0.3)), at), cell, 0.8)
			yard.pool(at - f.basis.z * 2.0, 6.0, BOARD_COLORS[cell] * 0.5)
			yard.mirror(at, size.x, 0.3, size.y, BOARD_COLORS[cell] * 0.7)

static func _rail(length: float, high: float) -> ArrayMesh:
	var steel := Color(0.16, 0.17, 0.2, 0.4)
	var parts: Array = [[RedlineKit.box(Vector3(0.5, 0.55, length)), RedlineKit.at(0, 0.275 - high * 0.5, 0), Color(0.24, 0.25, 0.29, 0.85)]]
	for y: float in [1.05, 1.7]:
		parts.append([RedlineKit.box(Vector3(0.07, 0.07, length)), RedlineKit.at(0, y - high * 0.5, 0), steel, 0.0, 0.6])
	parts.append([RedlineKit.box(Vector3(0.16, 0.1, length)), RedlineKit.at(0, high * 0.5 - 0.05, 0), steel, 0.0, 0.6])
	parts.append([RedlineKit.box(Vector3(0.05, 0.06, length)), RedlineKit.at(0.1, high * 0.5 - 0.06, 0), Color(0.1, 0.8, 1.0, 0.3), 3.0])
	var n := int(length / 3.0)
	for k in n + 1:
		parts.append([RedlineKit.box(Vector3(0.12, high, 0.12)), RedlineKit.at(0, 0, (float(k) / n - 0.5) * (length - 0.2)), steel, 0.0, 0.6])
	return RedlineKit.build(parts)

## Cover boxes become street kiosks: lit fronts on both sides, a neon frame, a board on the ends.
func _kiosks() -> void:
	var size := Vector3(6.1, 2.6, 2.44)
	var meshes: Array[ArrayMesh] = []
	for k in 4:
		meshes.append(_kiosk(size, SIGN_COLORS[[0, 1, 5, 3][k]]))
	var i := 0
	for b in ThemeKit.bodies(yard.arena, "Container"):
		YardFrame.dress_body(b, meshes[i % 4], "Kiosk")
		for z: float in [-1.0, 1.0]:
			var cell := (i * 3 + int(z > 0.0) * 2) % 8
			var at := b.transform * Vector3(0, 0, z * (size.z * 0.5 + 0.02))
			_wide(Transform3D(b.basis * Basis(Vector3.UP, 0.0 if z > 0.0 else PI) * Basis.from_scale(Vector3(KIOSK_FACE.x, KIOSK_FACE.y, 0.2)), at), cell, 0.85)
			var out := b.basis * Vector3(0, 0, z)
			if b.position.y < 2.0:
				yard.pool(at + out * 2.4, 6.5, BOARD_COLORS[cell] * 0.75)
		i += 1

static func _kiosk(size: Vector3, c: Color) -> ArrayMesh:
	var dark := Color(0.07, 0.075, 0.095, 0.4)
	var glow := Color(c.r, c.g, c.b, 0.3)
	var parts: Array = [[RedlineKit.box(size), Transform3D(), dark, 0.0, 0.4]]
	for x: float in [-1.0, 1.0]:
		parts.append([RedlineKit.box(Vector3(0.06, size.y * 0.72, size.z * 0.7)), RedlineKit.at(x * (size.x * 0.5 + 0.01), 0.1, 0), Color(1.0, 0.8, 0.55, 0.3), 0.9])
		for y: float in [-0.12, 0.42]:
			parts.append([RedlineKit.box(Vector3(0.1, 0.07, size.z * 0.72)), RedlineKit.at(x * (size.x * 0.5 + 0.03), y, 0), dark])
		for z: float in [-1.0, 1.0]:
			parts.append([RedlineKit.box(Vector3(0.09, size.y, 0.09)), RedlineKit.at(x * size.x * 0.5, 0, z * size.z * 0.5), glow, 2.6])
	for z: float in [-1.0, 1.0]:
		parts.append([RedlineKit.box(Vector3(size.x, 0.09, 0.09)), RedlineKit.at(0, size.y * 0.5, z * size.z * 0.5), glow, 2.6])
	parts.append([RedlineKit.box(Vector3(1.5, 0.35, 1.2)), RedlineKit.at(-1.4, size.y * 0.5 + 0.17, 0), Color(0.3, 0.31, 0.34, 0.5), 0.0, 0.5])
	return RedlineKit.build(parts)

## The corner posts are street lamps with four arms over the crossing.
func _masts() -> void:
	var steel := Color(0.12, 0.13, 0.15, 0.5)
	for b in ThemeKit.bodies(yard.arena, "FloodPole"):
		var high := ThemeKit.hide_box(b).y
		var parts: Array = [[RedlineKit.tube(0.2, 0.12, high + 2.0, 8), RedlineKit.at(0, 1.0, 0), steel, 0.0, 0.5],
			[RedlineKit.box(Vector3(0.1, 2.8, 0.44)), RedlineKit.at(0, -1.4, 0), Color(0.1, 0.7, 1.0, 0.3), 2.5]]
		var top := high * 0.5 + 1.8
		for k in 4:
			var a := Basis(Vector3.UP, k * PI * 0.5)
			parts.append([RedlineKit.box(Vector3(3.2, 0.1, 0.12)), Transform3D(a, a * Vector3(1.6, top, 0)), steel, 0.0, 0.5])
			parts.append([RedlineKit.box(Vector3(1.4, 0.08, 0.34)), Transform3D(a, a * Vector3(2.8, top - 0.08, 0)), Color(1.0, 0.8, 0.55, 0.3), 6.0])
			halo(b.position + a * Vector3(2.8, top, 0), 6.0, 6.0, look.lamp_color * 0.7)
		YardFrame.dress_body(b, RedlineKit.build(parts), "StreetLamp")
		yard.pool(b.position, 24.0, look.lamp_color * 0.8)
		yard.lamp(b.position + Vector3.UP * (top - 0.6), look.lamp_color, 2.2, 26.0)
