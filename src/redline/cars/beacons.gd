class_name RedlineBeacons
## The flashing bar on a patrol car's roof: the bar itself, and one additive mesh with a glare for each
## half and the light it throws on the road. Two draws, one shader each, shared by every patrol car.

const LAMPS := preload("res://src/redline/cars/beacons.gdshader")
const GLARE := preload("res://src/redline/cars/beacon_glare.gdshader")
const BAR := Vector3(1.08, 0.1, 0.24)
const SINK := 0.02  ## m the bar sits into the roof
const GLARE_M := 1.5  ## m from the middle of a lamp to where its glare ends
const POOL_M := 6.0  ## m the light reaches over the road
const ROOF_SHARE := 0.3  ## of the car's length: the roof is highest somewhere in the middle of it
const SEEN_M := 420.0

static var _lamps: ShaderMaterial
static var _glare: ShaderMaterial
static var _roofs: Dictionary = {}  ## mesh -> top of the roof, car space

## `body` is the car's far mesh, `box` its size; `who` only keeps two cars from blinking together.
static func make(body: MeshInstance3D, box: AABB, who: int) -> Node3D:
	if _lamps == null:
		_lamps = ShaderMaterial.new()
		_lamps.shader = LAMPS
		_glare = ShaderMaterial.new()
		_glare.shader = GLARE
	var out := Node3D.new()
	out.name = "Beacons"
	var top := roof(body, box)
	var bar := MeshInstance3D.new()
	bar.name = "Bar"
	var b := BoxMesh.new()
	b.size = BAR
	bar.mesh = b
	bar.material_override = _lamps
	bar.position = top + Vector3.UP * (BAR.y * 0.5 - SINK)
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glare := MeshInstance3D.new()
	glare.name = "Glare"
	glare.mesh = _glare_mesh()
	glare.material_override = _glare
	glare.position = Vector3(0.0, 0.0, top.z)
	glare.set_instance_shader_parameter(&"height", bar.position.y)
	glare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glare.custom_aabb = AABB(Vector3(-POOL_M, -0.5, -POOL_M), Vector3(POOL_M * 2.0, 4.0, POOL_M * 2.0))
	for mi: MeshInstance3D in [bar, glare]:
		mi.set_instance_shader_parameter(&"phase", float(who % 97) / 97.0)
		mi.visibility_range_end = SEEN_M
		out.add_child(mi)
	return out

## The highest point over the middle of the car: spoilers don't count.
static func roof(body: MeshInstance3D, box: AABB) -> Vector3:
	if _roofs.has(body.mesh):
		return _roofs[body.mesh]
	var best := Vector3(0.0, -INF, 0.0)
	for i in body.mesh.get_surface_count():
		for v: Vector3 in body.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			var p := body.transform * v
			if absf(p.x) < BAR.x * 0.5 and absf(p.z - box.get_center().z) < box.size.z * ROOF_SHARE * 0.5 and p.y > best.y:
				best = Vector3(0.0, p.y, p.z)
	if best.y == -INF:
		best = Vector3(0.0, box.end.y, box.get_center().z)
	_roofs[body.mesh] = best
	return best

static var _mesh: ArrayMesh
## UV = corner -1..1, UV2.x = which lamp (-1 left, +1 right), UV2.y = 1 on the road, 0 facing the eye.
static func _glare_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for card: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)]:
		var size := POOL_M if card.y > 0.0 else GLARE_M
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			st.set_uv(c)
			st.set_uv2(card)
			st.add_vertex(Vector3(card.x * BAR.x * 0.27, 0.0, 0.0) + (Vector3(c.x, 0.0, c.y) * size if card.y > 0.0 else Vector3.ZERO))
	_mesh = st.commit()
	return _mesh
