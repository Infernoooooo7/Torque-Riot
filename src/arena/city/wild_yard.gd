class_name WildYard
extends RedlineOpenWorld
## Open country round a RIOT arena with REDLINE's tools (2.1): shaped ground, pictured trees, rock and
## ranges on the horizon, and the yard's own floor. Each map says what it is made of in a recipe; its
## walls, cover, animals and weather stay its theme's (src/arena/themes/<id>.gd).

const LAND := 480.0  ## m: half the ground's size
const CELL_M := 11.0
const FLAT := 5.0  ## m past the wall before the ground rises
const SINK := 60.0  ## m the ground is dropped under the arena's own floor
const TRACK_CELL := 15.0  ## m: a circuit has more of its own to draw, so coarser ground and one range
const TRACK_GROUPS := 420.0  ## m: scenery round a circuit is drawn in fewer, bigger groups

var yard: YardFrame
var r: Dictionary
var _hills := FastNoiseLite.new()

## Recipe: "floor" texture slug + "floor_set" yard.gdshader parameters; "land" slug, "rock" slug,
## "land_set" terrain.gdshader parameters; "clear" m past the wall that stay flat, "rise" slope beyond, "lumps" m of hills, "lump_every" m;
## "trees_set" tree.gdshader parameters; "woods" [[card, count, near m, far m, scale from, to, tint], ...];
## "ranges" [[r0, r1, base, high, seed], ...] and "range_set" terrain parameters of those.
func raise(frame: YardFrame, recipe: Dictionary) -> Dictionary:
	yard = frame
	r = recipe
	to_sun = yard.to_sun
	if yard.track != null:
		coarse = TRACK_GROUPS
	_hills.seed = rng.seed & 0xFFFF
	_hills.frequency = 1.0 / float(r.get("lump_every", 160.0))
	_hills.fractal_octaves = 4
	var floor_set: Dictionary = {"marks": 4}
	floor_set.merge(r.get("floor_set", {}), true)
	yard.lay_ground(r["floor"], floor_set)
	if r.has("land"):
		_country()
	if r.has("woods"):
		tree_mat = shader("tree", {"atlas": load(TREES), "noise_tex": SurfaceValues.NOISE})
		_set_all(tree_mat, r.get("trees_set", {}))
		_woods()
	return yard.finish()

static func _set_all(m: ShaderMaterial, values: Dictionary) -> void:
	for k: String in values:
		m.set_shader_parameter(k, values[k])

func gap(p: Vector3, reach: float = 80.0, _over: float = INF) -> float:
	return yard.gap(p, reach)

func _country() -> void:
	var land := ThemeKit.TEX % [r["land"], r["land"]]
	var rock := ThemeKit.TEX % [r["rock"], r["rock"]]
	ground_mat = shader("terrain", {"ground_tex": load(land + "albedo.jpg"), "ground_normal": load(land + "normal.jpg"), "ground_orm": load(land + "orm.jpg"), "rock_orm": load(rock + "orm.jpg"), "rock_tex": load(rock + "albedo.jpg"),
		"rock_normal": load(rock + "normal.jpg"), "noise_tex": SurfaceValues.NOISE})
	_set_all(ground_mat, r.get("land_set", {}))
	ground = RedlineTerrain.new(Vector2.ONE * -LAND, Vector2.ONE * LAND * 2.0, CELL_M if yard.track == null else TRACK_CELL, _land)
	ground.build(self, ground_mat, -SINK * 0.5, 0.0)
	if r.has("ranges"):
		var far := ground_mat.duplicate() as ShaderMaterial
		peak_rings = 17  # a whole circle of them stands round every map
		peak_steps = 34
		far.set_shader_parameter("big_rock", 0.13)
		_set_all(far, r.get("range_set", {}))
		for e: Array in r["ranges"].slice(0, 1 if yard.track != null else 9):
			mountains(e[0], e[1], 0.0, 360.0, e[2], e[3], e[4], far, 1.0)

func _land(x: float, z: float) -> float:
	var out := yard.beyond(Vector3(x, 0, z))
	if out < -(CELL_M if yard.track == null else TRACK_CELL) * 1.5:
		return -SINK
	var clear: float = r.get("clear", FLAT)
	var up := clampf(out - clear, 0.0, LAND)
	return -0.12 + up * float(r.get("rise", 0.1)) + absf(_hills.get_noise_2d(x, z)) * float(r.get("lumps", 20.0)) * smoothstep(clear, clear + 70.0, out)

## Ground height where scenery may stand (the arena's own floor is flat).
func height(p: Vector3) -> float:
	return -0.1 if ground == null or yard.beyond(p) < 0.0 else ground.at(p.x, p.z)

func _woods() -> void:
	for e: Array in r["woods"]:
		var tint: Color = e[6]
		var near: float = e[2]
		var span: float = e[3] - near
		var left: int = e[1]
		for _k in left * 4:
			if left <= 0:
				break
			var deep := near + span * rng.randf() * rng.randf()  # thickest by the wall
			var p := _beside(deep)
			if yard.gap(p, near + 4.0) < near:
				continue
			left -= 1
			p.y = height(p) - 0.3
			tree(e[0], p, rng.randf_range(e[4], e[5]), tint, false)
	flush_trees(700.0, 2)

## A random place `deep` m outside the walls.
func _beside(deep: float) -> Vector3:
	var run: Array[Transform3D] = yard.fronts[rng.randi() % yard.fronts.size()]
	var f := run[rng.randi() % run.size()]
	return f.origin + f.basis.z * deep + f.basis.x * rng.randf_range(-1.0, 1.0) * (2.0 + deep * 0.9)

## Pictured trees at given places under a name of their own (one draw).
func cards(node_name: String, card: String, xforms: Array, tint: Color, quads: int = 3, more: Dictionary = {}) -> MultiMeshInstance3D:
	var mesh := card_mesh(card, quads)
	var m := tree_mat if tree_mat != null else shader("tree", {"atlas": load(TREES), "noise_tex": SurfaceValues.NOISE})
	m = m.duplicate() as ShaderMaterial
	_set_all(m, more)
	mesh.surface_set_material(0, m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		var k := rng.randf_range(0.82, 1.15)
		mm.set_instance_color(i, Color(tint.r * k * rng.randf_range(0.94, 1.06), tint.g * k, tint.b * k))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.set_meta("xforms", xforms)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	yard.arena.add_child(mmi)
	return mmi

## Set each transform's height to the ground's.
func settle(xforms: Array, sink: float = 0.2) -> Array:
	var out: Array = []
	for xf: Transform3D in xforms:
		xf.origin.y += height(xf.origin) - sink
		out.append(xf)
	return out
