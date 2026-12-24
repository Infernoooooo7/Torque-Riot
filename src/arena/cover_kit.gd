class_name CoverKit
extends RefCounted
## The cover of a RIOT arena, sculpted (2.8): sandstone hoodoos, basalt organ pipes, coral heads, crystal
## outcrops, mossy ruins, sawn ice, shrines and crushed cars. Every piece is one mesh with one surface, and
## a map shares one material, so ten pieces cost ten draws (they were up to six each). A few variants
## are built per map and used again turned round. Looks only: the box they stand for stays the collision.

const VARIANTS := 3  ## open-topped ones; one more carries another piece on its head
const REEF_LIGHT := 0.3  ## living coral glows a little in blue light
const SEAM := 0.03  ## m between blocks
const TRAFFIC := "res://assets/models/redline/traffic/%s.glb"
const TO_PRESS := "res://assets/models/redline/traffic/pressed/%s.res"  ## their far meshes' arrays, by tools/models/bake_far.gd
const CARS: Array[String] = ["saloon", "suv", "van"]
const CAR_COLORS: Array[Color] = [Color(0.5, 0.045, 0.035), Color(0.05, 0.16, 0.36), Color(0.6, 0.57, 0.5), Color(0.06, 0.24, 0.13),
	Color(0.68, 0.36, 0.03), Color(0.12, 0.13, 0.14), Color(0.16, 0.34, 0.42)]
const RUST := Color(0.3, 0.13, 0.06)
const KIND_GLASS := 14  ## as RedlineCivilianView.KINDS counts them
const KIND_PAINT := 15
const KIND_TRUNK := 16
const UNDERSIDE := -0.6  ## a face looking further down than this is never seen
const TINY := 0.0085  ## m2, twice a triangle's area
const DARK := Color(0.045, 0.045, 0.05)

var mat: ShaderMaterial
var rng: RandomNumberGenerator
var _raised := false  ## the piece being built stands on another one
var _noise := FastNoiseLite.new()
var _built: Dictionary = {}  ## variant -> ArrayMesh
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _i := PackedInt32Array()

## `slug` = the scanned stone, `values` = parameters of cover.gdshader.
func _init(p_rng: RandomNumberGenerator, slug: String, values: Dictionary = {}) -> void:
	rng = RandomNumberGenerator.new()
	rng.seed = p_rng.seed
	_noise.seed = rng.seed & 0xFFFF
	_noise.frequency = 0.55
	mat = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/cover.gdshader")
	var p := ThemeKit.TEX % [slug, slug]
	mat.set_shader_parameter("albedo_tex", load(p + "albedo.jpg"))
	mat.set_shader_parameter("normal_tex", load(p + "normal.jpg"))
	mat.set_shader_parameter("noise_tex", RedlineWorld.noise_texture())
	for k: String in values:
		mat.set_shader_parameter(k, values[k])

## Dress every cover box of the arena: `sculpt` is one of the functions below, called (size, loaded) and
## `loaded` = another piece stands on it. Returns the bodies.
func dress(arena: GreyboxArena, node_name: String, sculpt: Callable) -> Array:
	var bodies := ThemeKit.bodies(arena, "Container")
	for i in bodies.size():
		var b: StaticBody3D = bodies[i]
		var size := ThemeKit.hide_box(b)
		var loaded := false
		_raised = false
		for o: StaticBody3D in bodies:
			var d := o.position - b.position
			if Vector2(d.x, d.z).length() < 1.0:
				loaded = loaded or d.y > 0.5
				_raised = _raised or d.y < -0.5
		var key := -1 if loaded else (-2 if _raised else i % VARIANTS)
		if not _built.has(key):
			sculpt.call(size, loaded)
			_built[key] = _commit()
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = _built[key]
		if (i / VARIANTS) % 2 == 1:
			mi.rotation.y = PI
		b.add_child(mi)
	return bodies

# ------------------------------------------------------------------ the pieces

## Layered sandstone: hard beds stand out, soft ones are worn back.
func hoodoo(size: Vector3, loaded: bool) -> void:
	var beds: Array[float] = []
	var tones: Array[Color] = []
	for k in 9:
		beds.append(rng.randf_range(0.0, 0.10) if k % 2 == 0 else rng.randf_range(0.16, 0.34))
		tones.append(Color(0.95, 0.72, 0.55).lerp(Color(0.72, 0.42, 0.28), rng.randf()))
	beds[7] = 0.0
	beds[8] = 0.03
	var off := rng.randf() * 90.0
	_shell(Vector3.ZERO, size, Vector3i(14, 16, 6), func(p: Vector3) -> Array:
		var up := (p.y * 0.5 + 0.5) * 8.0 + _noise.get_noise_2d(p.x * 2.0 + off, p.z * 2.0) * 0.5
		var k := clampi(int(up), 0, 7)
		var t := smoothstep(0.3, 0.7, up - k)
		var worn := lerpf(beds[k], beds[k + 1], t)
		var rough := _noise.get_noise_3d(p.x * 5.0 + off, p.y * 3.0, p.z * 4.0)
		var q := _round(p, 0.45)
		var out := Vector3(q.x * (size.x * 0.5 - worn - absf(rough) * 0.22), p.y * size.y * 0.5, q.z * (size.z * 0.5 - worn * 0.8 - absf(rough) * 0.2))
		if p.y > 0.98 and not loaded:
			out.y -= 0.12 + absf(rough) * 0.35
		return [out, _shade(tones[k].lerp(tones[k + 1], t), (1.0 - worn * 1.6) * _foot(p.y)), Vector2(0, 1)])

## Six-sided basalt columns of uneven height; the ground glows between their feet.
func basalt(size: Vector3, loaded: bool) -> void:
	var r := 0.35
	var step := Vector2(r * 1.5, r * sqrt(3.0))
	var nx := int(size.x / step.x)
	var nz := int(size.z / step.y)
	var off := rng.randf() * 90.0
	for ix in nx:
		for iz in nz + (0 if ix % 2 == 1 else 1):
			var at := Vector2((ix - (nx - 1) * 0.5) * step.x, (iz - (nz - (1 if ix % 2 == 1 else 0)) * 0.5) * step.y)
			var tall := 1.0 if loaded else clampf(0.86 + _noise.get_noise_2d(at.x * 1.4 + off, at.y * 1.4) * 0.45 + rng.randf_range(-0.06, 0.06), 0.55, 1.12)
			var tone := Color(0.6, 0.55, 0.54).lerp(Color(1.0, 0.9, 0.84), rng.randf())
			_column(Vector3(at.x, -size.y * 0.5, at.y), r * rng.randf_range(0.93, 0.99), size.y * tall, 6, tone, rng.randf_range(-0.05, 0.05))

## Clear, pointed crystals growing out of a grey rock.
func crystals(size: Vector3, loaded: bool) -> void:
	_boulder(Vector3(0, -size.y * 0.25, 0), Vector3(size.x, size.y * 0.5, size.z), Color(0.78, 0.77, 0.82), Vector3i(12, 5, 6))
	var cols: Array[Color] = [Color(0.22, 0.5, 0.95), Color(0.45, 0.25, 0.95), Color(0.2, 0.75, 0.9)]
	for k in 15:
		var big := k < 5
		var along := (k + 0.5) / 5.0 * 2.0 - 1.0 if big else rng.randf_range(-1.0, 1.0)
		var foot := Vector3(along * size.x * 0.42, -size.y * 0.16, rng.randf_range(-0.3, 0.3) * size.z if big else rng.randf_range(-0.44, 0.44) * size.z)
		var lean := Vector3(foot.x * 0.09 + rng.randf_range(-0.2, 0.2), 1.0, foot.z * 0.35 + rng.randf_range(-0.15, 0.15)).normalized()
		var tall := size.y * (rng.randf_range(0.52, 0.72) if big else rng.randf_range(0.22, 0.42))
		if loaded:
			lean = Vector3.UP
			tall = minf(tall, size.y * 0.64)
		_crystal(foot, lean, rng.randf_range(0.26, 0.38) if big else rng.randf_range(0.1, 0.18), tall, cols[rng.randi() % cols.size()])

## A reef in small: rock, brain corals, tables and staghorns.
func coral(size: Vector3, loaded: bool) -> void:
	var tall := size.y * (1.06 if loaded else 0.66)  # one that carries another is rock to the top
	_boulder(Vector3(0, (tall - size.y) * 0.5, 0), Vector3(size.x, tall, size.z), Color(1.0, 0.84, 0.7), Vector3i(14, 7, 7))
	if loaded:
		for k in 6:  # corals on its sides instead
			var s := 1.0 if k % 2 == 0 else -1.0
			_table(Vector3((k - 2.5) * size.x * 0.17, rng.randf_range(-0.35, 0.1) * size.y, s * size.z * 0.42), rng.randf_range(0.35, 0.5), 0.3, Color(0.95, 0.55, 0.7).lerp(Color(1.0, 0.8, 0.5), rng.randf()))
		return
	var brains: Array[Color] = [Color(1.0, 0.75, 0.38), Color(0.75, 0.85, 0.42), Color(1.0, 0.55, 0.42)]
	var y := size.y * 0.1
	for k in 5:
		var r := rng.randf_range(0.5, 0.85)
		_dome(Vector3((k - 2) * size.x * 0.2 + rng.randf_range(-0.2, 0.2), y - 0.1, rng.randf_range(-0.25, 0.25) * size.z), Vector3(r * 1.15, r, r), brains[rng.randi() % 3], 2.0)
	for k in 4:
		var side := 1.0 if k % 2 == 0 else -1.0
		_table(Vector3(rng.randf_range(-0.42, 0.42) * size.x, y - 0.1, side * size.z * 0.3), rng.randf_range(0.55, 0.8), rng.randf_range(0.5, 0.95), Color(0.95, 0.5, 0.75).lerp(Color(1.0, 0.8, 0.5), rng.randf()))
	for k in 3:
		var root := Vector3((k - 1) * size.x * 0.36 + rng.randf_range(-0.3, 0.3), y, rng.randf_range(-0.2, 0.2) * size.z)
		var tone: Color = [Color(0.95, 0.5, 0.3), Color(0.9, 0.35, 0.5), Color(0.9, 0.8, 0.55)][k]
		for _b in 7:
			var way := Vector3(rng.randf_range(-0.8, 0.8), 1.0, rng.randf_range(-0.8, 0.8)).normalized()
			var mid := root + way * rng.randf_range(0.35, 0.55)
			_tube(root, mid, 0.09, 0.07, tone.darkened(0.25))
			for _t in 2:
				_tube(mid, mid + (way + Vector3(rng.randf_range(-0.7, 0.7), 0.5, rng.randf_range(-0.7, 0.7))).normalized() * rng.randf_range(0.2, 0.4), 0.065, 0.025, tone)

## Fallen temple walls: courses of worn blocks, the top one broken off.
func ruin(size: Vector3, loaded: bool) -> void:
	var courses := 4
	var h := size.y / courses
	for c in courses:
		var x := -size.x * 0.5 - (0.0 if c % 2 == 0 else rng.randf_range(0.2, 0.5))
		while x < size.x * 0.5 - 0.3:
			var w := rng.randf_range(0.8, 1.5)
			var from := maxf(x, -size.x * 0.5)
			var to := minf(x + w, size.x * 0.5)
			if size.x * 0.5 - to < 0.45:
				to = size.x * 0.5
			x = to
			if c == courses - 1 and not loaded and rng.randf() < 0.35:
				continue
			var tone := Color(0.74, 0.72, 0.64).lerp(Color(0.58, 0.58, 0.52), rng.randf())
			_block(Vector3((from + to) * 0.5, -size.y * 0.5 + h * (c + 0.5), rng.randf_range(-0.05, 0.05)),
				Vector3(to - from - SEAM, h - SEAM * 0.6, size.z - rng.randf_range(0.0, 0.2)), tone, 0.10, _foot(c / 2.0 - 1.0))

## Ice sawn from a lake, stacked, snow on top (the shader lays it).
func ice(size: Vector3, _loaded: bool) -> void:
	for r in 2:
		var x := -size.x * 0.5
		var cuts := 4 if r == 0 else 3
		for c in cuts:
			var w := size.x / cuts
			var tone := Color(0.5, 0.74, 0.86).lerp(Color(0.72, 0.88, 0.95), rng.randf())
			_block(Vector3(x + w * 0.5, -size.y * 0.5 + size.y * 0.5 * (r + 0.5), rng.randf_range(-0.07, 0.07)),
				Vector3(w - SEAM * 1.5, size.y * 0.5 - SEAM, size.z - 0.1), tone, 0.07, _foot(r * 0.7 - 0.5), 0.75)
			x += w

## A wayside shrine: stone foot, timber frame, paper screens and a swept tile roof.
func shrine(size: Vector3, _loaded: bool) -> void:
	var foot := size.y * 0.3
	var bottom := -size.y * 0.5
	for k in 5:
		var w := size.x / 5.0
		_block(Vector3(-size.x * 0.5 + w * (k + 0.5), bottom + foot * 0.5, 0), Vector3(w - SEAM * 0.6, foot, size.z), Color(0.8, 0.77, 0.72).darkened(rng.randf() * 0.15), 0.05, 0.85)
	var wood := Color(0.36, 0.055, 0.03)
	var beam := Color(0.11, 0.06, 0.04)
	var room := Vector3(size.x * 0.88, size.y * 0.52, size.z * 0.74)
	var mid := bottom + foot + room.y * 0.5
	_box(Vector3(0, mid, 0), room, Color(0.78, 0.72, 0.6), 0.75, 0.0)
	for sx in 6:
		var x := (sx / 5.0 - 0.5) * room.x
		for sz: float in [-0.5, 0.5]:
			_box(Vector3(x, mid, sz * room.z), Vector3(0.14, room.y, 0.14), wood, 0.9, 0.35)
	for sz: float in [-0.5, 0.5]:
		for y: float in [0.06, 0.36, 0.94]:
			_box(Vector3(0, bottom + foot + room.y * y, sz * room.z), Vector3(room.x + 0.16, 0.09 if y < 0.9 else 0.16, 0.09), wood if y > 0.9 else beam, 0.85, 0.3)
		for k in 16:
			_box(Vector3((k / 15.0 - 0.5) * room.x, bottom + foot + room.y * 0.65, sz * (room.z + 0.02)), Vector3(0.025, room.y * 0.58, 0.03), beam, 0.85, 0.0)
	_roof(Vector3(0, bottom + foot + room.y, 0), Vector3(size.x + 0.7, size.y * 0.3, size.z + 0.8), Color(0.1, 0.115, 0.13))

## Three cars out of the press, wheels off, rust where the paint cracked.
func crushed(size: Vector3, _loaded: bool) -> void:
	var h := size.y / 3.0
	for l in 3:
		var tone := CAR_COLORS[rng.randi() % CAR_COLORS.size()]
		_press(CARS[rng.randi() % CARS.size()], Vector3(0, -size.y * 0.5 + h * l, 0), Vector3(size.x, h * 1.06, size.z), tone, _foot(l - 1.0))

## Three fuel drums and a loose one: rolled hoops, a white band, dented and rusty at the foot.
static func fuel_drums() -> ArrayMesh:
	var seeded := RandomNumberGenerator.new()
	seeded.seed = 28
	var kit := CoverKit.new(seeded, "rusty_metal_02", {"uv_scale": 1.1, "bump": 0.5, "gain": 2.4})
	for d: Array in [[Vector3(-0.32, 0, -0.2), 0.0], [Vector3(0.32, 0, -0.22), 0.0], [Vector3(0.02, 0, 0.36), 0.0], [Vector3(0.0, 0.9, -0.02), 0.06]]:
		kit._drum(d[0], d[1])
	return kit._commit()

## One of them after the fire, its middle at the origin.
static func burnt_drum() -> ArrayMesh:
	var seeded := RandomNumberGenerator.new()
	seeded.seed = 29
	var kit := CoverKit.new(seeded, "rusty_metal_02", {"uv_scale": 1.1, "bump": 0.8, "gain": 1.6})
	kit._drum(Vector3(0, -0.44, 0), 0.0, Color(0.1, 0.05, 0.035), Color(0.13, 0.11, 0.1))
	return kit._commit()

func _drum(foot: Vector3, lean: float, red := Color(0.56, 0.045, 0.02), white := Color(0.78, 0.74, 0.66)) -> void:
	red = red.darkened(rng.randf() * 0.2)
	var r := 0.29
	var h := 0.88
	var n := 18
	var from := _v.size()
	var first := _i.size()
	var rows: Array = []  # radius, height, colour, light
	for band: Array in [[0.0, 0.3, red], [0.3, 0.36, red], [0.36, 0.6, white], [0.6, 0.66, red], [0.66, 1.0, red]]:
		for t: float in [0.0, 1.0]:
			rows.append([r, lerpf(band[0], band[1], t), band[2], 1.0])
	for hoop: float in [0.0, 0.33, 0.63, 1.0]:
		for row: Array in rows:
			if absf(row[1] - hoop) < 0.031 and row[1] != 0.36 and row[1] != 0.6:
				row[0] = r + 0.018
	rows.append([r - 0.02, 1.0, red, 0.9])
	rows.append([r - 0.03, 0.97, Color(0.4, 0.03, 0.02), 0.45])
	rows.append([0.001, 0.975, Color(0.5, 0.04, 0.03), 1.0])
	for row: Array in rows:
		var rust := smoothstep(0.16, 0.0, float(row[1])) * 0.7
		for u in n:
			var a := TAU * u / n
			var dent := _noise.get_noise_3d(cos(a) * 2.0 + foot.x * 9.0, float(row[1]) * 3.0, sin(a) * 2.0 + foot.z * 9.0)
			var k := float(row[0]) - maxf(0.0, dent) * 0.05
			_add(foot + Vector3(cos(a) * k + lean * float(row[1]) * h, float(row[1]) * h, sin(a) * k), Vector3.ZERO,
				_shade((row[2] as Color).lerp(RUST, clampf(rust + maxf(0.0, dent - 0.12) * 1.4, 0.0, 0.9)), float(row[3]) * lerpf(0.55, 1.0, smoothstep(0.0, 0.25, float(row[1]) + foot.y))), Vector2(0, 0.45), Vector2(0.35, 0))
	_ring(from, n, rows.size() - 1)
	_smooth(from, first)

# ------------------------------------------------------------------ what they are made of

## Darker towards the ground: -1 at the foot, 1 on top.
static func _foot(y: float) -> float:
	return lerpf(0.55, 1.0, smoothstep(-1.0, -0.1, y))

static func _shade(c: Color, light: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(light, 0.12, 1.0))

## A point of the unit cube with its upright edges rounded off by `k`.
static func _round(p: Vector3, k: float) -> Vector3:
	var m := maxf(absf(p.x), absf(p.z))
	if m < 0.001:
		return p
	var circle := Vector2(p.x, p.z).normalized() * m
	var by := k * clampf(absf(p.x * p.z), 0.0, 1.0)
	return Vector3(lerpf(p.x, circle.x, by), p.y, lerpf(p.z, circle.y, by))

func _add(p: Vector3, n: Vector3, c: Color, uv: Vector2, uv2: Vector2 = Vector2.ZERO) -> int:
	_v.append(p)
	_n.append(n)
	_c.append(c)
	_uv.append(uv)
	_uv2.append(uv2)
	return _v.size() - 1

## A flat four-sided face, corners clockwise as seen from outside.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, cols: Array, uvs: Array, uv2: Vector2 = Vector2.ZERO) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-12:
		n = (d - a).cross(c - a)
	n = n.normalized()
	var k := _add(a, n, cols[0], uvs[0], uv2)
	_add(b, n, cols[1], uvs[1], uv2)
	_add(c, n, cols[2], uvs[2], uv2)
	_add(d, n, cols[3], uvs[3], uv2)
	_i.append_array([k, k + 1, k + 2, k, k + 2, k + 3])

## A cube's skin (no underside) in seg.x * seg.y * seg.z fields, each point placed by `shape`(point of the
## unit cube) -> [position, colour, uv]; smooth all round.
func _shell(at: Vector3, _size: Vector3, seg: Vector3i, shape: Callable, uv2: Vector2 = Vector2.ZERO) -> void:
	var ids := {}
	var from := _v.size()
	var first := _i.size()
	var faces: Array = [[Vector3.RIGHT, Vector3.UP, Vector3.BACK, seg.x, seg.y], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD, seg.x, seg.y],
		[Vector3.FORWARD, Vector3.UP, Vector3.RIGHT, seg.z, seg.y], [Vector3.BACK, Vector3.UP, Vector3.LEFT, seg.z, seg.y],
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP, seg.x, seg.z]]
	for f: Array in faces:
		var grid := PackedInt32Array()
		var nu: int = f[3]
		var nv: int = f[4]
		for v in nv + 1:
			for u in nu + 1:
				var p: Vector3 = (f[2] as Vector3) + (f[0] as Vector3) * (u * 2.0 / nu - 1.0) + (f[1] as Vector3) * (v * 2.0 / nv - 1.0)
				var key := Vector3i((p * 1000.0).round())
				if not ids.has(key):
					var made: Array = shape.call(p)
					ids[key] = _add(at + made[0], Vector3.ZERO, made[1], made[2], uv2)
				grid.append(ids[key])
		for v in nv:
			for u in nu:
				var a := grid[v * (nu + 1) + u]
				var b := grid[(v + 1) * (nu + 1) + u]
				var c := grid[(v + 1) * (nu + 1) + u + 1]
				_i.append_array([a, b, c, a, c, grid[v * (nu + 1) + u + 1]])
	_smooth(from, first)

func _smooth(from: int, first: int) -> void:
	for t in range(first, _i.size(), 3):
		var a := _v[_i[t]]
		var n := (_v[_i[t + 2]] - a).cross(_v[_i[t + 1]] - a)
		for k in 3:
			_n[_i[t + k]] += n
	for k in range(from, _n.size()):
		_n[k] = _n[k].normalized() if _n[k].length_squared() > 0.0 else Vector3.UP

func _boulder(at: Vector3, size: Vector3, tone: Color, seg: Vector3i) -> void:
	var off := rng.randf() * 90.0
	_shell(at, size, seg, func(p: Vector3) -> Array:
		var lump := _noise.get_noise_3d(p.x * 3.4 + off, p.y * 1.4, p.z * 2.0) + _noise.get_noise_3d(p.x * 8.0, p.y * 3.0 + off, p.z * 5.0) * 0.5
		var q := _round(p, 0.55)
		var thin := 1.0 - 0.16 * smoothstep(-0.2, 1.0, p.y)
		var out := Vector3(q.x * (size.x * 0.5 * lerpf(1.0, thin, 0.5) - absf(lump) * 0.25), p.y * size.y * 0.5 - (absf(lump) * 0.4 if p.y > 0.98 else 0.0), q.z * (size.z * 0.5 * thin - absf(lump) * 0.3))
		return [out, _shade(tone, (0.95 - absf(lump) * 0.5) * _foot(p.y)), Vector2(0, 1)])

## A dressed stone or block of ice: soft edges, an uneven face.
func _block(at: Vector3, size: Vector3, tone: Color, chip: float, light: float, gloss: float = 0.0) -> void:
	var off := rng.randf() * 90.0
	var half := size * 0.5
	_shell(at, size, Vector3i(4, 3, 4), func(p: Vector3) -> Array:
		var edges := (1 if absf(p.x) > 0.99 else 0) + (1 if absf(p.y) > 0.99 else 0) + (1 if absf(p.z) > 0.99 else 0)
		var bite := (chip * (0.6 + absf(_noise.get_noise_3d(p.x * 3.0 + off, p.y * 3.0, p.z * 3.0)) * 1.6)) * (edges - 1) * 0.6 if edges > 1 else absf(_noise.get_noise_3d(p.x * 2.0 + off, p.y * 2.0, p.z * 2.0)) * chip * 0.5
		# The rows next to an edge move out to it, so only a narrow rim is worn.
		var q := Vector3(_spread(p.x), _spread(p.y), _spread(p.z))
		var out := Vector3(q.x * (half.x - bite), q.y * (half.y - bite), q.z * (half.z - bite))
		return [out, _shade(tone, light * (0.72 if edges > 1 else 1.0)), Vector2(0, 1)], Vector2(gloss, 0))

static func _spread(x: float) -> float:
	return signf(x) * pow(absf(x), 0.35)

## An upright prism with a worn top; `tip` m its top leans.
func _column(foot: Vector3, r: float, tall: float, sides: int, tone: Color, tip: float) -> void:
	var up := Vector3(tip, tall, tip * 0.6)
	var y1 := Vector3.UP * rng.randf_range(0.15, 0.4)
	var brim := up - Vector3.UP * 0.05
	var lava := Vector2(0.0 if _raised else rng.randf_range(0.2, 1.0), 1)
	var stone := Vector2(0, 1)
	var full := _shade(tone, 1.0)
	var worn := _shade(tone, 0.8)
	for k in sides:
		var a := Vector3(cos(TAU * k / sides), 0, sin(TAU * k / sides)) * r
		var b := Vector3(cos(TAU * (k + 1) / sides), 0, sin(TAU * (k + 1) / sides)) * r
		var m := (a + b) * 0.5
		for half: Array in [[m, a, true], [b, m, false]]:  # each face in two: light in the middle, dark in the joints
			var p: Vector3 = half[0]
			var q: Vector3 = half[1]
			var lp := 1.0 if half[2] else 0.3
			var lq := 0.3 if half[2] else 1.0
			_quad(foot + p, foot + p + y1, foot + q + y1, foot + q, [_shade(tone, lp * 0.5), _shade(tone, lp * 0.8), _shade(tone, lq * 0.8), _shade(tone, lq * 0.5)], [lava, stone, stone, lava])
			_quad(foot + p + y1, foot + p + brim, foot + q + brim, foot + q + y1, [_shade(tone, lp * 0.8), _shade(tone, lp), _shade(tone, lq), _shade(tone, lq * 0.8)], [stone, stone, stone, stone])
		_quad(foot + b + brim, foot + b * 0.86 + up, foot + a * 0.86 + up, foot + a + brim, [worn, full, full, worn], [stone, stone, stone, stone])
		_quad(foot + b * 0.86 + up, foot + up, foot + up, foot + a * 0.86 + up, [full, full, full, full], [stone, stone, stone, stone])

func _crystal(foot: Vector3, way: Vector3, r: float, tall: float, tone: Color) -> void:
	var x := way.cross(Vector3.FORWARD if absf(way.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(way)
	var turn := rng.randf() * TAU
	var point := foot + way * tall + (x * rng.randf_range(-0.4, 0.4) + z * rng.randf_range(-0.4, 0.4)) * r
	var plain := Vector2(0.0, 0.0)
	for k in 6:
		var a0 := turn + TAU * k / 6.0
		var a1 := turn + TAU * (k + 1) / 6.0
		var a := x * cos(a0) + z * sin(a0)
		var b := x * cos(a1) + z * sin(a1)
		var neck := way * tall * 0.72
		var root := _shade(tone.darkened(0.35), 0.7)
		var clear := _shade(tone.lerp(Color.WHITE, 0.28 + 0.12 * (k % 3)), 1.0)
		_quad(foot + b * r * 0.8, foot + neck + b * r, foot + neck + a * r, foot + a * r * 0.8, [root, clear, clear, root],
			[Vector2(1, 0), plain, plain, Vector2(1, 0)], Vector2(0.9, 0))
		_quad(foot + neck + b * r, point, point, foot + neck + a * r, [clear, _shade(Color.WHITE.lerp(tone, 0.35), 1.0), _shade(Color.WHITE.lerp(tone, 0.35), 1.0), clear],
			[plain, plain, plain, plain], Vector2(0.9, 0))

func _dome(at: Vector3, r: Vector3, tone: Color, kind: float) -> void:
	var from := _v.size()
	var first := _i.size()
	var round_ := 14
	var rows := 6
	for v in rows + 1:
		var a := PI * 0.5 * v / rows
		for u in round_:
			var t := TAU * u / round_
			var p := Vector3(cos(t) * cos(a), sin(a), sin(t) * cos(a))
			_add(at + p * r * (1.0 + _noise.get_noise_3dv(p * 2.0 + at) * 0.2), Vector3.ZERO, _shade(tone, 0.5 + 0.5 * sin(a)), Vector2(REEF_LIGHT, kind))
	_ring(from, round_, rows)
	_smooth(from, first)

## Joins rows of `n` points, bottom row first, into a skin.
func _ring(from: int, n: int, rows: int) -> void:
	for v in rows:
		for u in n:
			var a := from + v * n + u
			var b := from + v * n + (u + 1) % n
			_i.append_array([a, b, b + n, a, b + n, a + n])

func _lathe(at: Vector3, profile: Array, n: int, tone: Color, wave: float) -> void:
	var from := _v.size()
	var first := _i.size()
	for row: Vector3 in profile:  # radius, height, light
		for u in n:
			var t := TAU * u / n
			var k := 1.0 + _noise.get_noise_2d(cos(t) * 3.0 + at.x * 5.0, sin(t) * 3.0) * wave
			_add(at + Vector3(cos(t) * row.x * k, row.y, sin(t) * row.x * k), Vector3.ZERO, _shade(tone, row.z), Vector2(REEF_LIGHT, 0.5))
	_ring(from, n, profile.size() - 1)
	_smooth(from, first)

func _table(at: Vector3, r: float, tall: float, tone: Color) -> void:
	_lathe(at, [Vector3(0.16, 0, 0.55), Vector3(0.1, tall * 0.55, 0.65), Vector3(r * 0.6, tall * 0.88, 0.6), Vector3(r, tall, 0.85),
		Vector3(r * 0.98, tall + 0.05, 1.0), Vector3(r * 0.5, tall + 0.03, 0.9), Vector3(0.01, tall, 0.8)], 12, tone, 0.5)

func _tube(a: Vector3, b: Vector3, r0: float, r1: float, tone: Color) -> void:
	var way := (b - a).normalized()
	var x := way.cross(Vector3.FORWARD if absf(way.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(way)
	var from := _v.size()
	for row: Array in [[a, r0, 0.6], [b, r1, 1.0], [b + way * r1, 0.001, 1.0]]:
		for u in 5:
			var out := x * cos(TAU * u / 5.0) + z * sin(TAU * u / 5.0)
			_add(row[0] + out * row[1], out, _shade(tone.lerp(Color.WHITE, 0.4 * float(row[2]) - 0.24), row[2]), Vector2(REEF_LIGHT, 0.3))
	for v in 2:
		for u in 5:
			var p := from + v * 5 + u
			var q := from + v * 5 + (u + 1) % 5
			_i.append_array([p, q, q + 5, p, q + 5, p + 5])

func _box(at: Vector3, size: Vector3, tone: Color, light: float, gloss: float) -> void:
	var h := size * 0.5
	var c := _shade(tone, light)
	var under := _shade(tone, light * 0.6)
	var uv := Vector2(0, 0)
	for f: Array in [[Vector3.RIGHT, Vector3.BACK], [Vector3.LEFT, Vector3.FORWARD], [Vector3.FORWARD, Vector3.RIGHT], [Vector3.BACK, Vector3.LEFT]]:
		var u: Vector3 = f[0] * h
		var o: Vector3 = f[1] * h
		var y := Vector3.UP * h.y
		_quad(at + o - u - y, at + o - u + y, at + o + u + y, at + o + u - y, [under, c, c, under], [uv, uv, uv, uv], Vector2(gloss, 0))
	_quad(at + Vector3(-h.x, h.y, h.z), at + Vector3(-h.x, h.y, -h.z), at + Vector3(h.x, h.y, -h.z), at + h, [c, c, c, c], [uv, uv, uv, uv], Vector2(gloss, 0))

## A swept hip roof with rows of round tiles and a ridge; `size`: over the eaves.
func _roof(at: Vector3, size: Vector3, tone: Color) -> void:
	var from := _v.size()
	var first := _i.size()
	var nx := 56
	var nz := 12
	for v in nz + 1:
		for u in nx + 1:
			var x := u * 2.0 / nx - 1.0
			var z := v * 2.0 / nz - 1.0
			var d := maxf(absf(z), (absf(x) - 0.55) / 0.45)
			var y := pow(1.0 - clampf(d, 0.0, 1.0), 1.5) * size.y + pow(absf(x), 6.0) * absf(z) * 0.16
			var tile := 0.045 * (1.0 if u % 2 == 0 else -1.0)
			_add(at + Vector3(x * size.x * 0.5, y + tile + 0.1, z * size.z * 0.5), Vector3.ZERO, _shade(tone, 1.0 if u % 2 == 0 else 0.45), Vector2.ZERO, Vector2(0.45, 0))
	for v in nz:
		for u in nx:
			var a := from + v * (nx + 1) + u
			_i.append_array([a, a + nx + 2, a + 1, a, a + nx + 1, a + nx + 2])
	# wound so the tiles face up
	for t in range(first, _i.size(), 3):
		var keep := _i[t + 1]
		_i[t + 1] = _i[t + 2]
		_i[t + 2] = keep
	_smooth(from, first)
	_box(at + Vector3(0, 0.05, 0), Vector3(size.x * 0.97, 0.1, size.z * 0.95), Color(0.2, 0.05, 0.03), 0.6, 0.0)
	_box(at + Vector3(0, size.y + 0.14, 0), Vector3(size.x * 0.56, 0.16, 0.2), tone, 1.0, 0.4)

## The bake: a traffic car's far mesh as a file.
static func arrays_to_press(kind: String) -> MeshArrays:
	var scene := (load(TRAFFIC % kind) as PackedScene).instantiate()
	var out := MeshArrays.new()
	out.arrays = (scene.find_child("Far", true, false) as MeshInstance3D).mesh.surface_get_arrays(0)
	scene.free()
	return out

## A car of the traffic pressed into `size`, standing on `at`.
func _press(kind: String, at: Vector3, size: Vector3, tone: Color, light: float) -> void:
	var arr := (load(TO_PRESS % kind) as MeshArrays).arrays
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var box := AABB(v[0], Vector3.ZERO)
	for p in v:
		box = box.expand(p)
	var off := rng.randf() * 90.0
	var turned := -1.0 if rng.randf() < 0.5 else 1.0
	var bent := PackedVector3Array()
	for p in v:
		var q := (p - box.position) / box.size  # 0..1 each way
		var f := Vector3((q.z - 0.5) * turned, pow(q.y, 0.8), (0.5 - q.x) * turned)  # turned, not mirrored
		var dent := Vector3(_noise.get_noise_3d(p.x * 2.2 + off, p.y * 2.2, p.z * 2.2), _noise.get_noise_3d(p.x * 2.6, p.y * 2.6 + off, p.z * 2.6), _noise.get_noise_3d(p.x * 2.2, p.y * 2.2, p.z * 2.2 + off))
		bent.append(at + f * size + dent * Vector3(0.22, 0.26, 0.24))
	_box(at + Vector3(0, size.y * 0.42, 0), size * Vector3(0.84, 0.5, 0.8), DARK, 0.6, 0.0)  # no daylight through the gaps
	for t in range(0, idx.size(), 3):
		var ia := idx[t]
		if int(c[ia].b * 255.0 + 0.5) > 0:
			continue  # the wheels came off first
		var k := int(c[ia].g * 255.0 + 0.5)
		var painted := k == KIND_PAINT or k == KIND_TRUNK
		var a := bent[ia]
		var b := bent[idx[t + 1]]
		var d := bent[idx[t + 2]]
		var n := (d - a).cross(b - a)
		if n.y < UNDERSIDE * n.length() or n.length() < TINY:
			continue  # lies on the one below, or too small to see in a wreck
		n = n.normalized()
		for j in 3:
			var w := idx[t + j]
			var rusty := smoothstep(0.0, 0.35, _noise.get_noise_3dv(bent[w] * 1.7 + Vector3.ONE * off))
			var col := tone.lerp(RUST, rusty * 0.85) if painted else DARK
			var gloss := 0.0 if painted and rusty > 0.5 else (0.6 if k == KIND_GLASS else 0.22)
			_i.append(_add(bent[w], n, _shade(col, c[w].r * light), Vector2(0, 0.35 if painted else 0.0), Vector2(gloss, 0)))

func _commit() -> ArrayMesh:
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_NORMAL] = _n
	arr[Mesh.ARRAY_COLOR] = _c
	arr[Mesh.ARRAY_TEX_UV] = _uv
	arr[Mesh.ARRAY_TEX_UV2] = _uv2
	arr[Mesh.ARRAY_INDEX] = _i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat)
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_c = PackedColorArray()
	_uv = PackedVector2Array()
	_uv2 = PackedVector2Array()
	_i = PackedInt32Array()
	return mesh
