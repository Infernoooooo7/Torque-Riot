extends RefCounted
## Turned parts for build_models.gd and build_cars.gd: tyres, rims, discs.

## Tyre cross-section, inner bead -> over the tread -> outer bead: (radius / R, x / width, texture v).
## v matches tools/models/build_car_textures.gd (tread 0.36..0.64, grooves at 0.44 / 0.56).
const TYRE_PROFILE := [
	Vector3(0.70, -0.40, 0.0), Vector3(0.84, -0.49, 0.15), Vector3(0.94, -0.47, 0.27),
	Vector3(0.985, -0.42, 0.33), Vector3(1.0, -0.36, 0.36), Vector3(1.0, -0.12, 0.44), Vector3(1.0, 0.0, 0.5),
	Vector3(1.0, 0.12, 0.56), Vector3(1.0, 0.36, 0.64), Vector3(0.985, 0.42, 0.67), Vector3(0.94, 0.47, 0.73),
	Vector3(0.84, 0.49, 0.85), Vector3(0.70, 0.40, 1.0)]

## Surface of revolution about the X axis (wheels). `profile` points are (r, x, v); normals point to
## the left of the walk in the (r, x) plane (walking +x along a cylinder faces away from the axle).
## UV: u = around (0..1, seam duplicated), v from the profile, or planar over `planar_r` (discs).
static func turn(profile: Array, segs: int, planar_r: float = 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := profile.size()
	for j in n:
		var p: Vector3 = profile[j]
		var prev: Vector3 = profile[maxi(j - 1, 0)]
		var next: Vector3 = profile[mini(j + 1, n - 1)]
		var dr := next.x - prev.x
		var dx := next.y - prev.y
		var n2 := Vector2(dx, -dr).normalized()  # (r, x) components
		for k in segs + 1:
			var a := TAU * float(k) / segs
			var c := cos(a)
			var sn := sin(a)
			st.set_normal(Vector3(n2.y, n2.x * c, n2.x * sn).normalized())
			if planar_r > 0.0:
				st.set_uv(Vector2(0.5 + p.x * c / (2.0 * planar_r), 0.5 + p.x * sn / (2.0 * planar_r)))
			else:
				st.set_uv(Vector2(float(k) / segs, p.z))
			st.add_vertex(Vector3(p.y, p.x * c, p.x * sn))
	var row := segs + 1
	for j in n - 1:
		for k in segs:
			var i0 := j * row + k
			var i1 := i0 + 1
			var i2 := i0 + row
			var i3 := i2 + 1
			for tri in [[i0, i2, i1], [i1, i2, i3]]:
				st.add_index(tri[0])
				st.add_index(tri[1])
				st.add_index(tri[2])
	var m := st.commit()
	orient_to_normals(m)
	return m

## Godot front faces wind clockwise: make every triangle face the way its vertex normals point.
static func orient_to_normals(m: ArrayMesh) -> void:
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ind: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in range(0, ind.size(), 3):
		var face := (v[ind[i + 1]] - v[ind[i]]).cross(v[ind[i + 2]] - v[ind[i]])
		if face.dot(nr[ind[i]] + nr[ind[i + 1]] + nr[ind[i + 2]]) > 0.0:
			var t := ind[i + 1]
			ind[i + 1] = ind[i + 2]
			ind[i + 2] = t
	arr[Mesh.ARRAY_INDEX] = ind
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

## A profile given in shares of the radius and the width.
static func scaled(profile: Array, size: Vector2) -> Array:
	return profile.map(func(p: Vector3) -> Vector3: return Vector3(p.x * size.x, p.y * size.y, p.z))
