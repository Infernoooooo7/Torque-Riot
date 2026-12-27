class_name Roadside
extends RefCounted
## Plants, stones, cones, barriers and rubble beside the road, in both games (graphics brief 2, effect 1). Drawn by GPU
## instancing: one MultiMesh per kind and stretch of road, all plants of a stretch in one. What stands where follows
## from the seed in data/roadside/<place>.tres and nothing else, so every phone lays out the same. All of it stands
## behind the barriers, where no car gets to: pictures without colliders, and nothing for the network to know.
##
## Each stretch leaves the view as a whole (culling), takes simpler meshes with distance (the LODs saved in
## assets/models/roadside), and its things shrink away before it ends (shaders). GraphicsPreset.prop_density and
## prop_reach say how many and how far.

const CHUNK := 80.0  ## m of road, both sides, in one piece
const PLANTS := &"plants"
const ATLAS_CELL := Vector2(0.5, 0.25)
## The plants of assets/textures/roadside/plants.png: column, row, m wide, m high (tools/blender/roadside_plants.py).
const CARDS := {&"bush": Rect2(0, 0, 2.2, 1.45), &"leafy": Rect2(1, 0, 1.45, 0.86), &"scrub": Rect2(0, 1, 1.6, 0.98), &"twigs": Rect2(1, 1, 1.35, 0.8),
	&"fern": Rect2(0, 2, 1.7, 0.72), &"weeds": Rect2(1, 2, 1.15, 0.78), &"tuft": Rect2(0, 3, 1.45, 0.86), &"flowers": Rect2(1, 3, 1.2, 0.6)}
const SOLID: Array[StringName] = [&"rocks", &"stones", &"log", &"block", &"tyre", &"barrel", &"crate", &"bag", &"cone", &"barrier", &"rubble"]
const OFF_WALL := 0.15  ## m between a barrier and a solid thing
const STEP := 0.7  ## m between the two points that tell how steep it is
const TAKEN_CELL := 4.0
const KIT := "res://assets/textures/roadside/kit_"
const PLANT_ATLAS := "res://assets/textures/roadside/plants.png"

var nodes: Array[MultiMeshInstance3D] = []
var took_ms: float = 0.0
var kit_mat: ShaderMaterial
var plant_mat: ShaderMaterial
var _dry: float = 0.0
var _ends: PackedVector2Array = []  ## per node: how far its things are seen (HIGH), and how big it is itself
var _taken: Dictionary = {}  ## Vector2i -> PackedVector3Array of (x, z, radius): solid things so far

static var _card: ArrayMesh

static func mesh_of(what: StringName) -> Mesh:
	return load("res://assets/models/roadside/%s.res" % what) as Mesh

## Lays it out beside `place`'s road; the pieces become children of `parent`.
func _init(place: RoadsidePlace, look: RoadsideSet, parent: Node3D) -> void:
	var t0 := Time.get_ticks_usec()
	kit_mat = _material("res://src/shaders/roadside.gdshader", {"albedo_tex": load(KIT + "albedo.png"), "normal_tex": load(KIT + "normal.png"), "orm_tex": load(KIT + "orm.png"),
		"snow": look.snow, "snow_line": look.snow_line, "shine": look.shine})
	plant_mat = _material("res://src/shaders/roadside_plant.gdshader", {"atlas": load(PLANT_ATLAS), "snow": look.snow, "snow_line": look.snow_line, "gain": look.plant_gain, "glow_through": look.glow_through, "shine": look.shine})
	_dry = look.wetness
	wet(0.0)
	var pieces := maxi(1, roundi(place.length() / place.chunk()))
	var bags: Array[Dictionary] = []
	for c in pieces:
		bags.append({})
	for k in look.kinds.size():
		_sow(place, look, k, bags)
	_taken.clear()
	for c in pieces:
		for what: StringName in bags[c]:
			_lay(what, c, bags[c][what], parent, look.layout_seed)
			place.breathe()
	took_ms = (Time.get_ticks_usec() - t0) / 1000.0

func _material(file: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(file)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m

## One kind along the whole lap. Every group draws its numbers from (seed, kind, its own number) alone: a place that
## turns out to be taken never moves the others.
func _sow(place: RoadsidePlace, look: RoadsideSet, index: int, bags: Array[Dictionary]) -> void:
	var kind := look.kinds[index]
	var lap := place.length()
	var many := roundi(kind.per_100m * lap / 100.0 / ((kind.group.x + kind.group.y) * 0.5) / kind.cover)
	if many <= 0:
		return
	var card: Rect2 = CARDS.get(kind.what, Rect2())
	var solid := not CARDS.has(kind.what)
	var what: StringName = kind.what if solid else PLANTS
	var box := mesh_of(kind.what).get_aabb().size if solid else Vector3(card.size.x, card.size.y, card.size.x)
	var mask := FastNoiseLite.new()
	mask.seed = look.layout_seed * 31 + index
	mask.frequency = 1.0 / kind.patch
	mask.fractal_type = FastNoiseLite.FRACTAL_NONE
	var rng := RandomNumberGenerator.new()
	var spots: Array[Vector4] = []  # s, side, out, how thick it grows there
	var thick := PackedFloat32Array()
	for g in many:
		rng.seed = hash(Vector3i(look.layout_seed, index, g))
		var s := (g + rng.randf()) * lap / many
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var u := rng.randf()
		var out := lerpf(kind.band.x, kind.band.y, u * sqrt(u))
		var n := mask.get_noise_2d(s, side * 500.0 + out)
		spots.append(Vector4(s, side, out, n))
		thick.append(n)
	thick.sort()
	var least := thick[clampi(int((1.0 - kind.cover) * many), 0, many - 1)]
	for g in many:
		var at := spots[g]
		if at.w < least:
			continue
		if place.ground(at.x, at.y, at.z) == Vector3.INF:
			continue
		rng.seed = hash(Vector3i(look.layout_seed + 1, index, g))
		var company := rng.randi_range(kind.group.x, kind.group.y)
		for m in company:
			var away := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * kind.spread
			var scale := rng.randf_range(kind.size.x, kind.size.y)
			var tall := rng.randf_range(0.88, 1.12)
			var turn := rng.randf()
			var tint := kind.tint_a.lerp(kind.tint_b, rng.randf()) * rng.randf_range(0.86, 1.1)
			var flip := 1.0 if rng.randf() < 0.5 else -1.0
			if kind.in_line:
				away = Vector2((m - (company - 1) * 0.5) * kind.spread, away.y * 0.06)
			elif m == 0:
				away = Vector2.ZERO
			var r := maxf(box.x, box.z) * 0.5 * scale
			if kind.in_line:
				r = minf(box.x, box.z) * 0.5 * scale
			var s := fposmod(at.x + away.x, lap)
			var out := maxf(at.z + away.y, r + OFF_WALL if solid else kind.band.x)
			var p := place.ground(s, at.y, out)
			var q := place.ground(s, at.y, out + STEP)
			if p == Vector3.INF or q == Vector3.INF or p.y > kind.high_to or kind.on != 0 and place.paved(p) != (kind.on == 2):
				continue
			if rad_to_deg(atan2(absf(q.y - p.y), STEP)) > kind.max_slope or not place.is_clear(p, r if solid else 0.3) or solid and not _claim(p, r):
				continue
			var yaw := place.heading(s) + PI * 0.5 + (turn - 0.5) * 0.24 if kind.in_line else turn * TAU
			var basis := Basis(Vector3.UP, yaw)
			if kind.lean > 0.0:
				var uphill := (q - p).normalized()
				var up := uphill.cross(Vector3(-uphill.z, 0.0, uphill.x).normalized()) * -1.0
				basis = Basis(Quaternion(Vector3.UP, Vector3.UP.lerp(up if up.y > 0.0 else -up, kind.lean).normalized())) * basis
			var data := Color(0, 0, 0, kind.reach)
			if solid:
				basis = basis * Basis.from_scale(Vector3(scale, scale * tall, scale))
			else:
				basis = basis * Basis.from_scale(Vector3(card.size.x * scale, card.size.y * scale * tall, card.size.x * scale * flip * flip))
				data = Color(card.position.x * ATLAS_CELL.x, card.position.y * ATLAS_CELL.y, kind.sway, kind.reach)
			p.y -= kind.sink * scale + (absf(q.y - p.y) / STEP * r * 0.5 * (1.0 - kind.lean) if solid else 0.0)
			var bag := bags[mini(int(s / lap * bags.size()), bags.size() - 1)]
			if not bag.has(what):
				bag[what] = [[] as Array[Transform3D], PackedColorArray(), PackedColorArray()]
			(bag[what][0] as Array[Transform3D]).append(Transform3D(basis, p))
			for e: Array in [[1, Color(tint.r, tint.g, tint.b, 1.0)], [2, data]]:
				var list: PackedColorArray = bag[what][e[0]]
				list.append(e[1])
				bag[what][e[0]] = list

## Solid things keep out of each other.
func _claim(p: Vector3, r: float) -> bool:
	var c := Vector2i(floori(p.x / TAKEN_CELL), floori(p.z / TAKEN_CELL))
	for x in range(c.x - 1, c.x + 2):
		for z in range(c.y - 1, c.y + 2):
			for q: Vector3 in _taken.get(Vector2i(x, z), PackedVector3Array()):
				if Vector2(q.x - p.x, q.y - p.z).length() < (q.z + r) * 0.8:
					return false
	var here: PackedVector3Array = _taken.get(c, PackedVector3Array())
	here.append(Vector3(p.x, p.z, r))
	_taken[c] = here
	return true

func _lay(what: StringName, piece: int, bag: Array, parent: Node3D, layout_seed: int) -> void:
	var xf: Array[Transform3D] = bag[0]
	var tints: PackedColorArray = bag[1]
	var data: PackedColorArray = bag[2]
	var mesh := _cross() if what == PLANTS else mesh_of(what)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(layout_seed, piece, hash(String(what))))
	var order := PackedInt32Array(range(xf.size()))
	for i in range(order.size() - 1, 0, -1):  # a preset draws the first so many: mixed, so they thin out evenly
		var j := rng.randi_range(0, i)
		var keep := order[i]
		order[i] = order[j]
		order[j] = keep
	var box := AABB()
	var reach := 0.0
	var size := mesh.get_aabb()
	for i in xf.size():
		var one := xf[i] * size
		box = one if i == 0 else box.merge(one)
		reach = maxf(reach, data[i].a)
	box = box.grow(0.3)  # the wind
	var mid := box.get_center()
	var buf := PackedFloat32Array()
	buf.resize(xf.size() * 20)
	var w := 0
	for i in order:
		var b := xf[i].basis
		var o := xf[i].origin - mid
		for f: float in [b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
				tints[i].r, tints[i].g, tints[i].b, 1.0, data[i].r, data[i].g, data[i].b, data[i].a]:
			buf[w] = f
			w += 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xf.size()
	mm.buffer = buf
	var n := MultiMeshInstance3D.new()
	n.name = "Roadside_%s_%d" % [what, piece]
	n.multimesh = mm
	n.material_override = plant_mat if what == PLANTS else kit_mat
	n.position = mid
	n.custom_aabb = AABB(box.position - mid, box.size)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.set_meta(&"what", what)
	if DisplayServer.get_name() == "headless":  # its renderer keeps no instance data; tests read this
		n.set_meta(&"xforms", xf)
		n.set_meta(&"tints", tints)
	nodes.append(n)
	_ends.append(Vector2(reach, box.size.length() * 0.5))
	apply_to(nodes.size() - 1, GraphicsSettings.current)
	parent.add_child(n)

## Two crossed cards, 1 x 1 x 1 m, foot at the origin; every plant is this, stretched, with its own part of the atlas.
static func _cross() -> ArrayMesh:
	if _card != null:
		return _card
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(Vector2(clampf(q.x, 0.01, 0.99), clampf(1.0 - q.y, 0.01, 0.995)))
			st.set_normal(Vector3.UP)
			st.add_vertex(d * (q.x - 0.5) + Vector3.UP * q.y)
	st.index()
	_card = st.commit()
	return _card

func apply(p: GraphicsPreset) -> void:
	for i in nodes.size():
		apply_to(i, p)

func apply_to(i: int, p: GraphicsPreset) -> void:
	var share := p.prop_density if p != null else 1.0
	var mm := nodes[i].multimesh
	mm.visible_instance_count = -1 if share >= 1.0 else ceili(mm.instance_count * share)
	var far := p.prop_reach if p != null else 1.0
	nodes[i].visible = far > 0.0
	nodes[i].visibility_range_end = _ends[i].x * far + _ends[i].y

func wet(w: float) -> void:
	for m: ShaderMaterial in [kit_mat, plant_mat]:
		m.set_shader_parameter("wetness", maxf(_dry, w))

## How far things beside the road are seen, for the shaders that shrink them away (GraphicsSettings calls it).
static func live(p: GraphicsPreset) -> void:
	RenderingServer.global_shader_parameter_set(&"prop_reach", p.prop_reach)
