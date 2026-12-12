class_name DriveHarness
extends RefCounted
## Test helpers: build a small world under a TestCase and drive karts with InputFrames only.

const KART_SCENE := preload("res://src/kart/kart.tscn")

## A flat 64x64 m floor (8 m tiles) with walls, under `test`. Returns the world root.
static func flat_world(test: Node, tiles: int = 8, tile_size: float = 8.0) -> Node3D:
	var world := Node3D.new()
	world.name = "TestWorld"
	test.add_child(world)
	ArenaBuilder.floor_grid(world, tiles, tiles, tile_size, Vector3.ZERO)
	ArenaBuilder.walls(world, tiles * tile_size, 3.0, Vector3.ZERO)
	return world

static func spawn(world: Node3D, pos: Vector3, heading: float = 0.0) -> Kart:
	var kart: Kart = KART_SCENE.instantiate()
	kart.position = pos
	kart.rotation.y = heading
	world.add_child(kart)
	return kart

## Feed the same frame for `ticks` physics ticks.
static func drive(test: TestCase, kart: Kart, frame: InputFrame, ticks: int) -> void:
	for i in ticks:
		kart.set_input(frame)
		await test.get_tree().physics_frame

## Let the kart settle onto the floor with no input.
static func settle(test: TestCase, kart: Kart, ticks: int = 30) -> void:
	await drive(test, kart, InputFrame.new(), ticks)
