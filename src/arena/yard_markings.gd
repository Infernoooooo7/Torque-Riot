class_name YardMarkings
extends RefCounted
## Painted harbor-yard markings (owner play-test: "looks meh / dead"): yellow lane lines along the
## bot lap, white bay boxes under the crate spots, and hazard stripes along the top of the walls.
## Each set is one combined mesh (one draw call). Visual only, no collision.

const LINE_W := 0.22  ## m
const LIFT := 0.015  ## m above the asphalt (no z-fighting)
const BAY_HALF := 2.2  ## m, crate bay box half-size
const STRIPE_H := 0.35  ## m tall hazard band on top of the walls
const YELLOW := Color(0.95, 0.72, 0.1)
const WHITE := Color(0.85, 0.85, 0.82)

static func add(arena: GreyboxArena) -> Dictionary:
	var out := {}
	out["lines"] = _paint(arena, "LaneLines", _lane_quads(arena.get_waypoints()), YELLOW)
	out["bays"] = _paint(arena, "CrateBays", _bay_quads(arena.get_crate_points()), WHITE)
	out["stripes"] = _stripes(arena)
	return out

## Flat painted strips: [from, to] pairs on the ground.
static func _lane_quads(points: PackedVector3Array) -> Array:
	var segs: Array = []
	for i in points.size():
		segs.append([points[i], points[(i + 1) % points.size()]])
	return segs

static func _bay_quads(points: PackedVector3Array) -> Array:
	var segs: Array = []
	for c in points:
		var a := c + Vector3(-BAY_HALF, 0, -BAY_HALF)
		var b := c + Vector3(BAY_HALF, 0, -BAY_HALF)
		var d := c + Vector3(BAY_HALF, 0, BAY_HALF)
		var e := c + Vector3(-BAY_HALF, 0, BAY_HALF)
		segs.append_array([[a, b], [b, d], [d, e], [e, a]])
	return segs

static func _paint(arena: GreyboxArena, node_name: String, segs: Array, color: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for seg: Array in segs:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		a.y = LIFT
		b.y = LIFT
		var d := b - a
		if d.length() < 0.01:
			continue
		var side := d.normalized().cross(Vector3.UP) * LINE_W * 0.5
		for v in [a - side, a + side, b + side, a - side, b + side, b - side]:
			st.add_vertex(v)
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.55  # paint is a bit shinier than the asphalt, so it catches the wet glare
	m.cull_mode = BaseMaterial3D.CULL_DISABLED  # flat strips: never culled by winding
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(mi)
	return mi

## Yellow/black hazard band along the inner top edge of all four walls.
static func _stripes(arena: GreyboxArena) -> MeshInstance3D:
	var half := arena.tiles * arena.tile_size * 0.5
	var y0 := arena.wall_height - STRIPE_H
	var y1 := arena.wall_height + 0.01
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector3(-half, 0, -half), Vector3(half, 0, -half), Vector3(half, 0, half), Vector3(-half, 0, half)]
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var inward := (-a.lerp(b, 0.5)).normalized() * 0.02
		a += inward
		b += inward
		var length := a.distance_to(b)
		st.set_normal(inward.normalized())
		var verts := [Vector3(a.x, y0, a.z), Vector3(b.x, y0, b.z), Vector3(b.x, y1, b.z), Vector3(a.x, y1, a.z)]
		var uvs := [Vector2(0, 1), Vector2(length, 1), Vector2(length, 0), Vector2(0, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[k])
			st.add_vertex(verts[k])
	var m := StandardMaterial3D.new()
	m.albedo_texture = _hazard_texture()
	m.texture_repeat = true
	m.uv1_scale = Vector3(1.5, 1, 1)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.6
	var mi := MeshInstance3D.new()
	mi.name = "WallStripes"
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(mi)
	return mi

static var _hazard: ImageTexture
static func _hazard_texture() -> ImageTexture:
	if _hazard == null:
		var n := 32
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				img.set_pixel(x, y, YELLOW if posmod(x + y, n) < n / 2 else Color(0.06, 0.06, 0.06))
		img.generate_mipmaps()
		_hazard = ImageTexture.create_from_image(img)
	return _hazard
