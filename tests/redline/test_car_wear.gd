extends TestCase
## 2.7: a REDLINE car shows what it has been through: dents and scraped paint where it was hit, dirt of the
## world it drives in. A wrecked car comes back whole.

var world: Node3D

func before_each() -> void:
	world = RedlineCourse.world(self)

func _gas(steer: float = 0.0) -> InputFrame:
	return InputFrame.make(1.0, steer)

func _into_the_wall(deg: float, speed: float) -> RedlineCar:
	RedlineCourse.flat(world)
	RedlineCourse.wall(world, Vector3(0, 0, 800), Vector3(0, 0, -1500))  # on the car's right
	var into := deg_to_rad(deg)
	var c := RedlineCourse.car(world, "falcata_v10", Vector3(-3.0 - 25.0 * sin(into), 0, 0), -into)
	await physics_frames(10)
	RedlineCourse.rolling(c, speed)
	for t in 60 if speed > 40.0 else 180:
		await RedlineCourse.drive(self, c, _gas(), 1)
	return c

func _wear(c: RedlineCar) -> RedlineWear:
	return (c.visual as RedlineCarVisual).wear

func test_a_hard_hit_dents_the_corner_that_took_it() -> void:
	var c := await _into_the_wall(25.0, 50.0)
	var w := _wear(c)
	assert_gt(w.dents.size(), 0, "a dent")
	if w.dents.is_empty():
		return
	var d := w.dents[0]
	var box := (c.visual as RedlineCarVisual).body_aabb()
	assert_gt(d.x, box.size.x * 0.25, "on the right, where the wall was")
	assert_lt(d.z, 0.0, "at the front")
	assert_true(d.w > 0.01 and d.w < RedlineWear.RULES.dent_max + 0.001, "%.3f m deep" % d.w)
	assert_gt(w.scrapes.y, w.scrapes.x, "and the paint is scraped on that side")

func test_a_brush_only_scrapes() -> void:
	var c := await _into_the_wall(3.0, 30.0)
	assert_eq(_wear(c).dents.size(), 0, "no dent from leaning on a wall")
	assert_gt(_wear(c).scrapes.y, 0.0, "but the paint has marks")

func test_the_whole_body_bends_together_at_every_distance() -> void:
	var c := await _into_the_wall(25.0, 50.0)
	var v := c.visual as RedlineCarVisual
	assert_gt(_wear(c).dents.size(), 0)
	for level in 3:
		assert_eq(v.lod_body(level).get_instance_shader_parameter(&"dent_0"), _wear(c).dents[0], "LOD%d has the dent" % level)

func test_only_the_worst_dents_stay_and_near_ones_join() -> void:
	var w := RedlineWear.new()
	for k in 9:
		w.hit(Vector3(0.9 if k % 2 == 0 else -0.9, 0.5, -2.0 + k * 0.5), 6.0 + k)
	assert_eq(w.dents.size(), RedlineWear.MOST)
	var least := INF
	for d in w.dents:
		least = minf(least, d.w)
	assert_gt(least, w.depth_of(6.0), "the small ones gave way")
	w.clear()
	w.hit(Vector3(0.9, 0.5, -2.0), 10.0)
	var once := w.dents[0].w
	w.hit(Vector3(0.88, 0.5, -1.95), 10.0)
	assert_eq(w.dents.size(), 1, "the same corner again: one dent")
	assert_gt(w.dents[0].w, once, "deeper")
	for k in 40:
		w.hit(Vector3(0.9, 0.5, -2.0), 40.0)
	assert_near(w.dents[0].w, RedlineWear.RULES.dent_max, 0.001, "never through the engine")

func test_dirt_gathers_with_the_road_and_rain_washes_it_off() -> void:
	var w := RedlineWear.new()
	w.drive(RedlineWear.RULES.dirt_metres * 0.5, 0.0)
	var half := w.dirt
	w.drive(RedlineWear.RULES.dirt_metres * 0.5, 0.0)
	assert_gt(half, 0.1)
	assert_gt(w.dirt, half)
	assert_true(w.dirt <= 1.0)
	var before := w.dirt
	w.drive(RedlineWear.RULES.wash_metres, 1.0)
	assert_lt(w.dirt, before * 0.6, "washed")

func test_a_wrecked_car_comes_back_whole() -> void:
	var c := await _into_the_wall(25.0, 50.0)
	assert_gt(_wear(c).dents.size(), 0)
	c.wreck(1)
	await RedlineCourse.drive(self, c, _gas(), 5)
	assert_gt(_wear(c).dents.size(), 1, "a wreck crumples it")
	c.respawn_at(Vector3(-30, 0, 0), 0.0)
	await RedlineCourse.drive(self, c, _gas(), 3)
	assert_eq(_wear(c).dents.size(), 0, "a straight car")
	assert_near(_wear(c).scrapes.length(), 0.0, 0.001)
	assert_eq((c.visual as RedlineCarVisual).lod_body(0).get_instance_shader_parameter(&"dent_0"), Vector4.ZERO)
