class_name ArenaBuilder
extends RefCounted
## Helpers that build greybox geometry (static bodies on world layer 1). Used by the greybox arena
## and by tests that need a specific layout (seam grid, ramps, walls).

const WORLD_LAYER := 1
const FLOOR_CHUNK := 2  ## floor tiles per visual chunk side
const FLOOR_ACROSS := 5  ## at most this many chunks along a side: a circuit\'s big floor was 49 draws

## A floor grid (top surface at y=0): flat visual chunks, per-tile collision. Collision is ONE static body with a
## box shape per tile: Jolt's enhanced internal-edge removal only smooths edges between shapes of the
## same body, so tiles merged this way have no seam bumps (DECISIONS.md, M1 seam test).
static func floor_grid(parent: Node3D, tiles_x: int, tiles_z: int, tile_size: float, center: Vector3,
		mat: Material = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Floor"
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	parent.add_child(body)
	var origin := center - Vector3(tiles_x * tile_size, 0, tiles_z * tile_size) * 0.5
	var bs := BoxShape3D.new()
	bs.size = Vector3(tile_size, 1.0, tile_size)
	for ix in tiles_x:
		for iz in tiles_z:
			var shape := CollisionShape3D.new()
			shape.shape = bs
			shape.position = origin + Vector3((ix + 0.5) * tile_size, -0.5, (iz + 0.5) * tile_size)
			body.add_child(shape)
	# Visuals: flat top-surface chunks of `chunk` x `chunk` tiles, no shadow casting (the floor
	# shades nothing). Fewer draws than one box per tile, small enough that the Mobile renderer's
	# per-mesh light limit still picks the lights near each chunk.
	var chunk := maxi(FLOOR_CHUNK, ceili(float(maxi(tiles_x, tiles_z)) / FLOOR_ACROSS))
	for cx in range(0, tiles_x, chunk):
		for cz in range(0, tiles_z, chunk):
			var nx := mini(chunk, tiles_x - cx)
			var nz := mini(chunk, tiles_z - cz)
			var pm := PlaneMesh.new()
			pm.size = Vector2(nx * tile_size, nz * tile_size)
			if mat != null:
				pm.material = mat
			var mi := MeshInstance3D.new()
			mi.name = "FloorChunk_%d_%d" % [cx / FLOOR_CHUNK, cz / FLOOR_CHUNK]
			mi.mesh = pm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = origin + Vector3((cx + nx * 0.5) * tile_size, 0.0, (cz + nz * 0.5) * tile_size)
			body.add_child(mi)
	return body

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
	parent.add_child(body, true)  # readable unique names (Container, Container2, ...) for dressing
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
