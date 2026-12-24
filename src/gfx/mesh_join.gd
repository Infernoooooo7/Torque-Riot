class_name MeshJoin
extends RefCounted
## Joins shapes into one mesh on the CPU (2.13.1). SurfaceTool.append_from asks the renderer for each shape
## back, which makes the phone's graphics chip finish everything first: RIOT did it dozens of times while
## its home and every match opened. A PrimitiveMesh can hand its own arrays over instead.

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _t := PackedFloat32Array()
var _uv := PackedVector2Array()
var _i := PackedInt32Array()

func add(shape: PrimitiveMesh, xf: Transform3D = Transform3D()) -> void:
	var arr := shape.get_mesh_arrays()
	var base := _v.size()
	_v.append_array(xf * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	var turn := Transform3D(xf.basis.inverse().transposed().orthonormalized(), Vector3.ZERO)
	_n.append_array(turn * (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array))
	var tan: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
	if not xf.basis.is_equal_approx(Basis.IDENTITY):
		for k in range(0, tan.size(), 4):
			var d := turn.basis * Vector3(tan[k], tan[k + 1], tan[k + 2])
			tan[k] = d.x
			tan[k + 1] = d.y
			tan[k + 2] = d.z
	_t.append_array(tan)
	_uv.append_array(arr[Mesh.ARRAY_TEX_UV])
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if base > 0:
		for k in ix.size():
			ix[k] += base
	_i.append_array(ix)

func arrays() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_TANGENT] = _t
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_INDEX] = _i
	return a

## Adds the joined shapes to `mesh` as one surface.
func commit(mesh: ArrayMesh = null, mat: Material = null) -> ArrayMesh:
	if mesh == null:
		mesh = ArrayMesh.new()
	if _v.is_empty():
		return mesh
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays())
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh
