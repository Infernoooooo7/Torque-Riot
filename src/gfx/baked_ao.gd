class_name BakedAO
## 1.0.1: ambient occlusion baked in code when a venue is built (stage 6 stand-in: LightmapGI baking is
## editor-only in Godot 4.7 and our venues are generated). Light that can't reach the corner where a
## wall meets the ground: a soft dark strip on the ground along the wall foot, and wall faces that
## darken towards the ground. Mobile-friendly: unshaded, multiplied, no lights, one draw per strip.

const STRIP_WIDTH := 1.4  ## m of ground darkened out from a wall
const STRIP_Y := 0.03  ## above the floor and the road ribbon, under the kerbs
const FOOT_DARK := 0.5  ## ground right at the wall is multiplied by this
const FACE_FOOT := 0.55  ## wall face colour at the ground
const FACE_RISE := 0.8  ## share of the wall height over which the face brightens back

static var _mat: StandardMaterial3D

## 1.0.11 fix: the Mobile renderer keeps colour at half scale in its 10-bit buffer and multiply
## blending doesn't undo it, so a multiply by k came out as k / 2 (white darkened everything by half).
## Multiply materials feed 2x on Mobile (1x on Forward+). albedo_color is sRGB: convert the gain.
static func mul_gain() -> float:
	return 2.0 if RenderingServer.get_current_rendering_method() == "mobile" else 1.0

static func mul_albedo() -> Color:
	var g := mul_gain()
	return Color(g, g, g).linear_to_srgb()

static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		_mat.albedo_color = mul_albedo()
		_mat.vertex_color_use_as_albedo = true
		_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat

## A ground strip along wall feet. Each segment: [a, b, inward_a, inward_b] (points on the ground at
## the wall face, unit directions away from the wall). Dark along a..b, fading out STRIP_WIDTH away.
static func ground_strip(node_name: String, segments: Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color(FOOT_DARK, FOOT_DARK, FOOT_DARK)
	for s: Array in segments:
		var a: Vector3 = s[0] + Vector3.UP * STRIP_Y
		var b: Vector3 = s[1] + Vector3.UP * STRIP_Y
		var a2: Vector3 = a + (s[2] as Vector3) * STRIP_WIDTH
		var b2: Vector3 = b + (s[3] as Vector3) * STRIP_WIDTH
		for v: Array in [[a, dark], [b, dark], [b2, Color.WHITE], [a, dark], [b2, Color.WHITE], [a2, Color.WHITE]]:
			st.set_color(v[1])
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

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
