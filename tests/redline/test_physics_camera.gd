extends TestCase
## REDLINE-PHYS: the chase camera, driven through InputFrames.

const Z := Vector3.ZERO

var world: Node3D
var car: RedlineCar
var cam: RedlineCamera

func _init() -> void:
	timeout_s = 60.0

func before_each() -> void:
	Prefs.set_value("access", "camera_view", "chase")
	world = RedlineCourse.world(self)

func after_each() -> void:
	Prefs.set_value("access", "reduced_motion", false)
	Prefs.set_value("access", "shake", 1.0)
	Prefs.set_value("access", "camera_view", "chase")

func _start(id: String, speed: float, pos: Vector3 = Z) -> void:
	car = RedlineCourse.car(world, id, pos)
	cam = RedlineCamera.new()
	world.add_child(cam)
	cam.follow(car)
	await physics_frames(10)
	RedlineCourse.rolling(car, speed)
	await physics_frames(3)

## Against the visual: both move on the same tick.
func _behind() -> float:
	return -(cam.lens().global_position - car.visual.global_position).dot(car.forward_dir())

func _high() -> float:
	return (cam.lens().global_position - car.visual.global_position).dot(car.visual_up())

func _look() -> Vector3:
	return -cam.lens().global_basis.z

func test_low_and_close_at_any_speed() -> void:
	RedlineCourse.flat(world)
	await _start("solenne_w16", 0.0)
	for speed: float in [0.0, 50.0, 110.0]:
		RedlineCourse.rolling(car, speed)
		await RedlineCourse.drive(self, car, InputFrame.make(0.5), 60)
		assert_gt(_behind(), 4.6, "the whole car in frame at %.0f m/s" % speed)
		assert_lt(_behind(), 7.0, "never left behind")
		assert_gt(_high(), 1.2)
		assert_lt(_high(), 2.6, "low")
		# The car sits in the lower middle, the road ahead fills the rest.
		var at := _look().angle_to(car.visual.global_position + Vector3.UP * 0.6 - cam.lens().global_position)
		assert_lt(rad_to_deg(at), cam.lens().fov * 0.5, "car on screen")

func test_speed_and_nitro_widen_the_lens() -> void:
	RedlineCourse.flat(world)
	await _start("falcata_v10", 0.0)
	var rest := cam.lens().fov
	RedlineCourse.rolling(car, 80.0)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0), 90)
	var fast := cam.lens().fov
	assert_gt(fast, rest + 10.0)
	car.add_nitro(1.0, &"test")
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, 0.0, false, true), 60)
	assert_gt(cam.lens().fov, fast + 5.0, "nitro kicks")
	assert_lt(cam.lens().fov, 100.0, "but no fish-eye")

func test_power_pulls_back_brakes_push_in() -> void:
	RedlineCourse.flat(world)
	await _start("nocturne_x", 30.0)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0), 60)
	var pulling := _behind()
	await RedlineCourse.drive(self, car, InputFrame.make(-1.0), 60)
	assert_gt(pulling, _behind() + 0.5)

func test_a_drift_shows_the_flank_and_leans() -> void:
	RedlineCourse.flat(world)
	await _start("tanuki_s", 50.0)
	await RedlineCourse.drive(self, car, InputFrame.make(1.0, 1.0, true), 90)
	var flat_look := Vector3(_look().x, 0, _look().z).normalized()
	var seen := rad_to_deg(flat_look.angle_to(car.forward_dir()))
	assert_gt(seen, 12.0, "the car is turned in the frame")
	assert_lt(seen, 45.0)
	assert_gt(absf(cam.lens().global_basis.x.y), 0.02, "horizon leans")

func test_looks_into_the_corner() -> void:
	RedlineCourse.flat(world)
	await _start("falcata_v10", 40.0)
	await RedlineCourse.drive(self, car, InputFrame.make(0.7, 1.0), 90)
	var travel := car.get_velocity().normalized()
	assert_gt(travel.cross(_look()).dot(Vector3.DOWN), 0.0, "turned right of the travel, into the right-hander")

func test_follows_slopes_without_touching_the_road() -> void:
	RedlineCourse.road(world, 1600.0, 40.0, func(s: float) -> float: return 10.0 * (1.0 - cos(maxf(s, 0.0) * TAU / 300.0)))
	await _start("falcata_v10", 60.0)
	var lowest := INF
	var steepest := 0.0
	for i in 700:
		await RedlineCourse.drive(self, car, InputFrame.make(1.0 if car.get_speed() < 60.0 else 0.0), 1)
		var p := cam.lens().global_position
		var hit := cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 20.0, 1))
		if not hit.is_empty():
			lowest = minf(lowest, p.y - (hit["position"] as Vector3).y)
		steepest = maxf(steepest, rad_to_deg(asin(_look().y)))
	assert_gt(lowest, 0.45, "lens clear of the road (%.2f m)" % lowest)
	assert_gt(steepest, 5.0, "looks up the climb")

func test_walls_never_come_between() -> void:
	RedlineCourse.flat(world)
	RedlineCourse.wall(world, Vector3(-20, 0, 3.4), Vector3(20, 0, 3.4), 6.0)
	await _start("brisk_rs", 0.0)
	await physics_frames(20)
	assert_lt(cam.lens().global_position.z, 3.3)

func test_reduced_motion_and_shake_settings() -> void:
	RedlineCourse.flat(world)
	await _start("solenne_w16", 105.0)
	var moved: Array[float] = []
	for mode in 3:
		Prefs.set_value("access", "shake", 0.0 if mode == 1 else 1.0)
		Prefs.set_value("access", "reduced_motion", mode == 2)
		var most := 0.0
		for i in 40:
			await RedlineCourse.drive(self, car, InputFrame.make(1.0), 1)
			most = maxf(most, Vector2(cam.lens().h_offset, cam.lens().v_offset).length())
		moved.append(most)
	assert_gt(moved[0], 0.003, "the road shakes the lens a little at 380 km/h")
	assert_lt(moved[0], 0.06, "only a little")
	assert_eq(moved[1], 0.0, "Screen shake at 0")
	assert_eq(moved[2], 0.0, "Reduced motion")

func test_landing_dips_and_settles() -> void:
	RedlineCourse.road(world, 1600.0, 20.0, func(s: float) -> float: return clampf(s - 100.0, 0.0, 24.0) * 0.176 if s < 124.5 else 0.0)
	await _start("nocturne_x", 80.0)
	var landed: Array[bool] = [false]
	car.landed.connect(func(_s: float) -> void: landed[0] = true)
	var dip := 0.0
	for i in 400:
		await RedlineCourse.drive(self, car, InputFrame.make(1.0), 1)
		if landed[0]:
			dip = minf(dip, cam._dip)
	assert_lt(dip, -0.05, "the camera feels the landing")
	assert_lt(absf(cam._dip), 0.01, "and settles")

func test_views_and_look_back() -> void:
	RedlineCourse.flat(world)
	await _start("brisk_rs", 30.0)
	cam.set_view("far")
	await RedlineCourse.drive(self, car, InputFrame.make(1.0), 5)
	assert_gt(_behind(), 7.0)
	cam.set_view("hood")
	await RedlineCourse.drive(self, car, InputFrame.make(1.0), 5)
	assert_lt(_behind(), 1.0, "on the car")
	cam.set_view("chase")
	var back := InputFrame.make(1.0)
	back.look_back = true
	await RedlineCourse.drive(self, car, back, 5)
	assert_lt(_behind(), -3.0, "in front of it")
	assert_lt(_look().dot(car.forward_dir()), -0.8, "looking back")
	cam.start_tv(PackedVector3Array([Vector3(20, 5, -200), Vector3(-20, 5, -400)]))
	await RedlineCourse.drive(self, car, InputFrame.make(1.0), 5)
	assert_eq(cam.view, "tv")
	assert_gt(_look().dot((car.get_kart_position() - cam.global_position).normalized()), 0.99, "filming the car")
