class_name RedlineRamps
extends RefCounted
## Stunt ramps on a REDLINE circuit (2.2). They stand beside the fast line, on straights
## whose flight comes down on the road again (tools/redline/ramps.gd finds the places and writes them into
## the track). Racing past them costs nothing; taking one is air, a trick and nitro.

const RULES: RedlineStuntRules = preload("res://data/redline/stunts.tres")
const NODE := "Ramps"
const TWIST := &"twist"  ## meta of the body: +1 rolls a car to the right, -1 to the left
const ROAD := &"road"  ## meta of the body: the TrackPath it stands on
const ALL := &"all_ramps"  ## meta of the track: the extra ones stand there too
const FRAMES := 9  ## stations along a ramp
const SUNK := 0.04  ## m the foot starts under the road, so there is no step
const SKIRT := 0.5  ## m the sides reach into the ground
const SEE := 700.0  ## m

## Ramps of this circuit: {"kind": "ramp", "from": m from the line, "lane": m right of the middle}. The ones
## marked "extra" only stand there in Stunt Run.
static func spots(t: RedlineTrack, all: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for q in t.def3.pieces("ramp"):
		if all or not bool(q.get("extra", false)):
			out.append(q)
	return out

# ------------------------------------------------------------------ building them

## Put them on the road (again: Stunt Run wants more of them).
static func build(t: RedlineTrack, all: bool = false) -> void:
	var old := t.get_node_or_null(NODE)
	if old != null:
		t.remove_child(old)
		old.queue_free()
	t.set_meta(ALL, all)
	var here := spots(t, all)
	if here.is_empty():
		return
	var root := Node3D.new()
	root.name = NODE
	var everything: Array = []
	for twist: int in [0, 1, -1]:
		var ramps: Array = []
		for s in here:
			if twist_of(t, s) == twist:
				ramps.append(_frames(t, s))
				everything.append([ramps.back(), twist])
		if not ramps.is_empty():
			var b := _solid(ramps, twist)
			b.set_meta(ROAD, t.path)
			root.add_child(b)
	t.add_child(root)
	if GreyboxArena.wants_dressing():
		root.add_child(_look(everything))

## Every second ramp of a circuit is twisted: its lip leans towards the middle of the road and rolls the car
## over. 0 = straight, +1 = to the right, -1 = to the left.
static func twist_of(t: RedlineTrack, spot: Dictionary) -> int:
	for i in t.def3.pieces("ramp").size():
		if is_same(t.def3.pieces("ramp")[i], spot) or t.def3.pieces("ramp")[i] == spot:
			return 0 if i % 2 == 0 else (-1 if float(spot["lane"]) > 0.0 else 1)
	return 0

## Solid ramps standing at these places (foot, -Z = the way up), for tests and flat ground.
static func body(at: Array[Transform3D], twist: int = 0) -> StaticBody3D:
	var ramps: Array = []
	for xf in at:
		var frames: Array[Transform3D] = []
		for k in FRAMES:
			frames.append(xf.translated_local(Vector3(0, 0, -RULES.length * k / (FRAMES - 1.0))))
		ramps.append(frames)
	return _solid(ramps, twist)

static func _frames(t: RedlineTrack, spot: Dictionary) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for k in FRAMES:
		var s := float(spot["from"]) + RULES.length * k / (FRAMES - 1.0)
		var i := t.path.index_at(s)
		var x := t.path.across_at(i).normalized()
		var z := -t.path.dir_at(s).normalized()
		var y := z.cross(x).normalized()
		out.append(Transform3D(Basis(x, y, x.cross(y)), t.path.surface_point(s, float(spot["lane"]))))
	return out

static func _high(k: int) -> float:
	return RULES.height * pow(k / (FRAMES - 1.0), RULES.curve) - SUNK * (1.0 - k / (FRAMES - 1.0))

static func flank(high: float) -> float:
	return high / tan(deg_to_rad(RULES.flank_deg))

## Corners of a station: foot left, top left, top right, foot right.
static func _ring(f: Transform3D, k: int, twist: int = 0) -> PackedVector3Array:
	var h := _high(k)
	var lean := RULES.width * 0.5 * tan(deg_to_rad(RULES.twist_deg * pow(k / (FRAMES - 1.0), 2.0))) * twist
	var w := RULES.width * 0.5
	var left := w + flank(maxf(h + lean, 0.0) + SKIRT)
	var right := w + flank(maxf(h - lean, 0.0) + SKIRT)
	return PackedVector3Array([f * Vector3(-left, -SKIRT, 0), f * Vector3(-w, h + lean, 0), f * Vector3(w, h - lean, 0),
		f * Vector3(right, -SKIRT, 0)])

static func _solid(ramps: Array, twist: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.set_meta(TWIST, twist)
	b.collision_layer = ArenaBuilder.WORLD_LAYER
	b.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.0
	b.physics_material_override = pm
	for frames: Array in ramps:
		var faces := PackedVector3Array()
		for k in FRAMES - 1:
			var a := _ring(frames[k], k, twist)
			var c := _ring(frames[k + 1], k + 1, twist)
			for q in 3:
				faces.append_array([a[q], c[q], a[q + 1], a[q + 1], c[q], c[q + 1]])
		var e := _ring(frames[FRAMES - 1], FRAMES - 1, twist)
		faces.append_array([e[0], e[1], e[2], e[0], e[2], e[3]])
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		b.add_child(cs)
	return b

## One mesh for all of them ([stations, twist]). UV: across 0..1, metres along. UV2.x: 0 the top, 1 the sides and the
## back. UV2.y: the twist.
static func _look(ramps: Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ramp: Array in ramps:
		var frames: Array = ramp[0]
		var twist: int = ramp[1]
		for k in FRAMES - 1:
			var a := _ring(frames[k], k, twist)
			var c := _ring(frames[k + 1], k + 1, twist)
			var va := RULES.length * k / (FRAMES - 1.0)
			var vc := RULES.length * (k + 1) / (FRAMES - 1.0)
			for q in 3:
				var part := 0.0 if q == 1 else 1.0
				_quad(st, [a[q], c[q], c[q + 1], a[q + 1]], [Vector2(0, va), Vector2(0, vc), Vector2(1, vc), Vector2(1, va)], part, twist)
		var e := _ring(frames[FRAMES - 1], FRAMES - 1, twist)
		_quad(st, [e[0], e[3], e[2], e[1]], [Vector2(0, 0), Vector2(RULES.width, 0), Vector2(RULES.width, RULES.height), Vector2(0, RULES.height)], 1.0, twist)
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "Look"
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://src/shaders/redline/ramp.gdshader")
	m.set_shader_parameter("long", RULES.length)
	mi.material_override = m
	mi.visibility_range_end = SEE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _quad(st: SurfaceTool, p: Array, uv: Array, part: float, twist: int) -> void:
	var o: Vector3 = p[0]
	var n: Vector3 = ((p[2] as Vector3) - o).cross((p[1] as Vector3) - o).normalized()
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(n)
		st.set_uv(uv[k])
		st.set_uv2(Vector2(part, twist))
		st.add_vertex(p[k])
