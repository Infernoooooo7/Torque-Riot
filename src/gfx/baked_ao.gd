class_name BakedAO
## 1.0.1: ambient occlusion worked out in code when a venue is built (LightmapGI baking is editor-only and our
## venues are generated). Light that can't reach the corner where a wall meets the ground: a soft dark strip on
## the ground along its foot, and wall faces that darken towards the ground. Mobile-friendly: no lights, one draw.
## 2.15: black laid over the ground instead of a multiply, which can't fade into fog on the Mobile renderer
## (far walls stood on hard black lines in every fog).

const NAME := "ground_shade"
const GROUP := &"ground_shade"  ## goes with GraphicsPreset.occlusion
const STRIP_Y := 0.03  ## above the floor and the road ribbon, under the kerbs
const FACE_FOOT := 0.55  ## wall face colour at the ground
const FACE_RISE := 0.8  ## share of the wall height over which the face brightens back
## How the shade runs out from the foot: share of the width, share of the darkness (as a wall hides the sky).
## Across UV.x of the strips, so one band of triangles does.
const FALL: Array[Vector2] = [Vector2(0.0, 1.0), Vector2(0.2, 0.6), Vector2(0.5, 0.22), Vector2(1.0, 0.0)]
const FALL_PIXELS := 64
const TURN := 3  ## steps round a box's corner

static var _mat: StandardMaterial3D

## Black, as strong as the vertex colour's alpha: what it covers keeps 1 - alpha of its light.
static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.resource_name = NAME
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.albedo_color = Color.BLACK
		_mat.vertex_color_use_as_albedo = true
		_mat.albedo_texture = _fall()
		_mat.texture_repeat = false
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.render_priority = -1  # before anything else that is see-through
	return _mat

static func _fall() -> GradientTexture1D:
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	g.offsets = PackedFloat32Array(FALL.map(func(p: Vector2) -> float: return p.x))
	g.colors = PackedColorArray(FALL.map(func(p: Vector2) -> Color: return Color(1, 1, 1, p.y)))
	var t := GradientTexture1D.new()
	t.width = FALL_PIXELS
	t.gradient = g
	return t

## A ground strip along wall feet. Each segment: [a, b, out_a, out_b] (points on the ground at the wall's
## face, unit directions away from the wall). Dark along a..b, gone data/shade.tres's foot_width away.
## `under`: triangles (three points each) as dark as the foot, for ground that things stand on.
static func ground_strip(node_name: String, segments: Array, under: PackedVector3Array = PackedVector3Array()) -> MeshInstance3D:
	var v := ShadeValues.values()
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var up := Vector3.UP * STRIP_Y
	for s: Array in segments:
		var a: Vector3 = s[0] + up
		var b: Vector3 = s[1] + up
		var a2 := a + (s[2] as Vector3) * v.foot_width
		var b2 := b + (s[3] as Vector3) * v.foot_width
		if a != b:
			verts.append_array([a, b, b2])
			uvs.append_array([Vector2.ZERO, Vector2.ZERO, Vector2.RIGHT])
		verts.append_array([a, b2, a2])
		uvs.append_array([Vector2.ZERO, Vector2.RIGHT, Vector2.RIGHT])
	for p in under:
		verts.append(p + up)
		uvs.append(Vector2.ZERO)
	cols.resize(verts.size())
	cols.fill(Color(0, 0, 0, v.foot_dark))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	if not verts.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	switched(mi)
	return mi

## `g` shows only while GraphicsPreset.occlusion is on.
static func switched(g: GeometryInstance3D) -> void:
	g.add_to_group(GROUP)
	g.visible = GraphicsSettings.current == null or GraphicsSettings.current.occlusion

## Shade under and round boxes that stand on the ground, one draw for all: [[Transform3D, size], ...].
static func feet(node_name: String, boxes: Array) -> MeshInstance3D:
	var segs: Array = []
	var under := PackedVector3Array()
	for box: Array in boxes:
		var xf: Transform3D = box[0]
		var half: Vector3 = (box[1] as Vector3) * 0.5
		var ring: Array = []  # points along the foot with the way out from there
		var c := PackedVector3Array()
		for k in 4:
			var out := Basis(Vector3.UP, -PI * 0.5 * k)  # (+x, +z), then on round
			var corner := out * Vector3(half.x if k % 2 == 0 else half.z, 0, half.z if k % 2 == 0 else half.x)
			var at := xf * Vector3(corner.x, -half.y, corner.z)
			at.y = 0.0
			c.append(at)
			for t in TURN + 1:
				ring.append([at, (xf.basis * (out * Vector3(cos(PI * 0.5 * t / TURN), 0, sin(PI * 0.5 * t / TURN)))).normalized()])
		for i in ring.size():
			var n: Array = ring[(i + 1) % ring.size()]
			segs.append([ring[i][0], n[0], ring[i][1], n[1]])
		under.append_array([c[0], c[1], c[2], c[0], c[2], c[3]])
	return ground_strip(node_name, segs, under)

## A mesh from arrays, with vertex colours that darken towards y = 0 (wall faces).
static func shade_by_height(arr: Array, height: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return out
	var cols := PackedColorArray()
	cols.resize(verts.size())
	for i in verts.size():
		var k := lerpf(FACE_FOOT, 1.0, clampf(verts[i].y / maxf(0.01, height * FACE_RISE), 0.0, 1.0))
		cols[i] = Color(k, k, k)
	arr[Mesh.ARRAY_COLOR] = cols
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out

## A material that shows the baked face shading (a copy: the original is shared with the floor).
static func with_vertex_ao(mat: Material) -> Material:
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader == ThemeKit.SURFACE:
		var s := mat.duplicate() as ShaderMaterial
		s.set_shader_parameter(&"shade", true)
		return s
	var m := mat as StandardMaterial3D
	if m == null:
		return mat
	var c := m.duplicate() as StandardMaterial3D
	c.vertex_color_use_as_albedo = true
	return c
