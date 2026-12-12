extends TestCase
## M1-12: chase cam behind the kart, FOV kick with speed, look-back, no clipping through walls.

var world: Node3D
var kart: Kart
var cam: KartCamera

func before_each() -> void:
	world = DriveHarness.flat_world(self, 12)
	kart = DriveHarness.spawn(world, Vector3(0, 0, 40))
	cam = KartCamera.new()
	world.add_child(cam)
	cam.follow(kart)
	await DriveHarness.settle(self, kart)

func _offset() -> Vector3:
	return cam.camera().global_position - kart.get_kart_position()

func test_camera_behind_and_above() -> void:
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 60)
	var off := _offset()
	assert_lt(off.dot(kart.forward_dir()), -2.0, "behind the kart")
	assert_gt(off.y, 0.8, "above the kart")

func test_fov_kicks_with_speed() -> void:
	var rest := cam.camera().fov
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 120)
	assert_gt(cam.camera().fov, rest + kart.tuning.cam_fov_kick * 0.5)

func test_look_back_points_backwards() -> void:
	await DriveHarness.drive(self, kart, InputFrame.make(1.0), 30)
	var f := InputFrame.make(1.0)
	f.look_back = true
	await DriveHarness.drive(self, kart, f, 3)
	assert_gt(_offset().dot(kart.forward_dir()), 2.0, "camera now in front, looking back")
	var look := -cam.camera().global_transform.basis.z
	assert_lt(look.dot(kart.forward_dir()), -0.5, "looking opposite to heading")

func test_spring_arm_stays_in_front_of_wall() -> void:
	var wall_dist := 2.5
	ArenaBuilder.box(world, Vector3(10, 6, 0.5), Transform3D(Basis(), kart.get_kart_position() + Vector3(0, 3, wall_dist)))
	await DriveHarness.settle(self, kart, 20)
	var cam_z := cam.camera().global_position.z
	assert_lt(cam_z, kart.get_kart_position().z + wall_dist - 0.2, "camera between kart and wall")
