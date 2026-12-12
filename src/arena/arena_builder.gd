class_name ArenaBuilder
extends RefCounted
## Helpers that build greybox geometry (static bodies on world layer 1). Used by the greybox arena
## and by tests that need a specific layout (seam grid, ramps, walls).

const WORLD_LAYER := 1

## A grid of separate floor tiles (separate bodies on purpose: exercises seams). Top surface at y=0.
static func floor_grid(parent: Node3D, tiles_x: int, tiles_z: int, tile_size: float, center: Vector3,
		mat: Material = null) -> void:
	var origin := center - Vector3(tiles_x * tile_size, 0, tiles_z * tile_size) * 0.5
	for ix in tiles_x:
		for iz in tiles_z:
			var pos := origin + Vector3((ix + 0.5) * tile_size, -0.5, (iz + 0.5) * tile_size)
			box(parent, Vector3(tile_size, 1.0, tile_size), Transform3D(Basis(), pos), mat, "Floor_%d_%d" % [ix, iz])

## A static box with collision and a mesh.
static func box(parent: Node3D, size: Vector3, xform: Transform3D, mat: Material = null,
		node_name: String = "Box") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	body.transform = xform
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	body.add_child(shape)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	if mat != null:
		bm.material = mat
	mi.mesh = bm
	body.add_child(mi)
	parent.add_child(body)
	return body

## A ramp rising along -Z from `start` (bottom edge centre at y=0), angle in degrees.
static func ramp(parent: Node3D, start: Vector3, width: float, length: float, angle_deg: float,
		mat: Material = null) -> StaticBody3D:
	var a := deg_to_rad(angle_deg)
	var thickness := 0.5
	var basis := Basis(Vector3.RIGHT, a)
	var center_local := Vector3(0, -thickness * 0.5, -length * 0.5)
	var pos := start + basis * center_local
	return box(parent, Vector3(width, thickness, length), Transform3D(basis, pos), mat, "Ramp")

## Four walls enclosing a square floor of `size` centred at `center`.
static func walls(parent: Node3D, size: float, height: float, center: Vector3, mat: Material = null) -> void:
	var h := size * 0.5
	var t := 1.0
	for spec: Array in [[Vector3(0, 0, -h - t * 0.5), Vector3(size + 2 * t, height, t)],
			[Vector3(0, 0, h + t * 0.5), Vector3(size + 2 * t, height, t)],
			[Vector3(-h - t * 0.5, 0, 0), Vector3(t, height, size)],
			[Vector3(h + t * 0.5, 0, 0), Vector3(t, height, size)]]:
		var p: Vector3 = spec[0]
		box(parent, spec[1], Transform3D(Basis(), center + p + Vector3(0, height * 0.5, 0)), mat, "Wall")
