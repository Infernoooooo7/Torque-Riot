class_name ScannedProps
extends RefCounted
## Places the map's photo-scanned props (realism stage 1, 0.14.0): data/props/prop_sets.tres lists them
## per theme ("_race" adds trackside clutter on every circuit). Circuits: beside the road beyond the
## barriers, clear of every part of the road, the grandstand and each other. Brawl yard: a ring outside
## the walls. One MultiMesh (one draw) per prop kind; visual only (no collision).

const SETS: PropSets = preload("res://data/props/prop_sets.tres")
const TRIES_PER_PROP := 25
const GAP := 0.4  ## m between neighbouring props
const SEED_SALT := 1709

static func place(arena: GreyboxArena) -> Node3D:
	var root := Node3D.new()
	root.name = "ScannedProps"
	arena.add_child(root)
	var entries: Array = []
	var t := arena as RaceTrack
	if t != null:
		entries.append_array(SETS.sets.get("_race", []))
	entries.append_array(SETS.sets.get(arena.theme.id, []))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(arena.theme.id) + (hash(t.track_def.id) if t != null else 0) + SEED_SALT
	var taken: Array = []  ## [pos, radius]
	if t != null:
		var stand := t.find_child("Grandstand", false, false)
		if stand != null:
			for c: Vector3 in stand.get_meta("footprint", []):
				taken.append([c, 3.0])
	var density := GraphicsSettings.current.prop_density if GraphicsSettings.current != null else 1.0
	var shadow_xf: Array = []  ## a soft dark patch under each prop (0.14.1): grounds them without a shadow pass
	for e: Dictionary in entries:
		var mesh := load("res://assets/models/%s/%s_prop.res" % [e["slug"], e["slug"]]) as Mesh
		if mesh == null:
			continue
		var aabb := mesh.get_aabb()
		var xforms: Array = []
		for i in int(round(int(e["count"]) * density)):
			var xf := _spot(arena, t, e, aabb, rng, taken)
			if xf == Transform3D():
				continue
			var foot := maxf(aabb.size.x, aabb.size.z) * xf.basis.get_scale().x * CONTACT_SPREAD
			shadow_xf.append(Transform3D(xf.basis.orthonormalized().scaled(Vector3(foot, 1, foot)), xf.origin + Vector3.UP * CONTACT_Y))
			for k in maxi(1, int(e.get("stack", 1))):  # tyre stacks
				var level := xf
				level.origin.y += aabb.size.y * xf.basis.get_scale().y * k
				level.basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(xf.basis.get_scale()) if k > 0 else xf.basis
				xforms.append(level)
		# One MultiMesh per map quarter: the renderer culls the quarters out of view.
		var quarters := {}
		for xf: Transform3D in xforms:
			var q := (1 if xf.origin.x >= 0.0 else 0) + (2 if xf.origin.z >= 0.0 else 0)
			if not quarters.has(q):
				quarters[q] = []
			(quarters[q] as Array).append(xf)
		for q: int in quarters:
			var mmi := ThemeKit.scatter(root, "%s_%d" % [e["slug"], q], mesh, quarters[q])
			if bool(e.get("shadow", false)):
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if not shadow_xf.is_empty():
		ThemeKit.scatter(root, "ContactShadows", _contact_quad(), shadow_xf)
	return root

const CONTACT_SPREAD := 1.35  ## patch size vs the prop's footprint
const CONTACT_Y := 0.035  ## just above the floor and the road
const CONTACT_DARK := 0.35  ## how dark the middle gets (multiplied)

static var _quad: PlaneMesh
static func _contact_quad() -> PlaneMesh:
	if _quad != null:
		return _quad
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	var grad := Gradient.new()
	grad.set_color(0, Color(CONTACT_DARK, CONTACT_DARK, CONTACT_DARK).linear_to_srgb())  # read as sRGB
	grad.set_color(1, Color.WHITE)
	g.gradient = grad
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.albedo_color = BakedAO.mul_albedo()  # 1.0.11: Mobile renderer multiply fix (see BakedAO)
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.albedo_texture = g
	_quad = PlaneMesh.new()
	_quad.size = Vector2.ONE
	_quad.material = m
	return _quad

## A placement for one prop, or an identity transform when no free spot was found.
static func _spot(arena: GreyboxArena, t: RaceTrack, e: Dictionary, aabb: AABB, rng: RandomNumberGenerator,
		taken: Array) -> Transform3D:
	for attempt in TRIES_PER_PROP:
		var sc := rng.randf_range(float(e["scale_min"]), float(e["scale_max"]))
		var r := maxf(aabb.size.x, aabb.size.z) * 0.5 * sc
		var off := rng.randf_range(float(e["off_min"]), float(e["off_max"]))
		var pos: Vector3
		var yaw := rng.randf() * TAU
		if t != null:
			var s := rng.randf() * t.path.length
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var edge := t.track_def.road_width * 0.5 + t.track_def.runoff + RaceTrack.BARRIER_THICKNESS
			pos = t.path.pos_at(s) + t.path.right_at(t.path.index_at(s)) * side * (edge + off + r)
			if bool(e.get("align", false)):
				yaw = t.path.heading_at(s) + PI * 0.5
			if not t._clear_of_road(pos, off * 0.5 + r):
				continue
		else:
			var half := arena.tiles * arena.tile_size * 0.5
			pos = ThemeKit.ring(1, half + off + r, half + off + r + 1.0, rng)[0]
		var free := true
		for o: Array in taken:
			if (o[0] as Vector3).distance_to(pos) < float(o[1]) + r + GAP:
				free = false
				break
		if not free:
			continue
		taken.append([pos, r])
		return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), pos)
	return Transform3D()
