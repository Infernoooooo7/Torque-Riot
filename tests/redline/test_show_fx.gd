extends TestCase
## REDLINE-SHOW-FX: effects follow the car, the presets and Reduced motion, and never grow.

func _session(extra: Dictionary = {}) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	var settings := {"mode": Redline.MODE, "track": "proving_ground", "bots": 3, "seed": 7, "map": "harbor", "race_laps": 1}
	settings.merge(extra, true)
	s.setup(true, settings, {1: {"name": "Tester"}})
	s.create_presentation(false)
	s.set_physics_process(false)
	return s

func _budget(preset: String, reduced: bool = false) -> RedlineFxBudget:
	return RedlineFxBudget.make(GraphicsSettings.PRESETS.find(preset), reduced, 1.0, RedlineFx.TUNING)

func test_presets_set_the_budget() -> void:
	var low := _budget("LOW")
	var mid := _budget("MEDIUM")
	var high := _budget("HIGH")
	assert_true(low.streaks == 0.0 and not low.trails and not low.blur and low.particles < 1.0, "LOW is light")
	assert_true(mid.streaks > 0.0 and mid.trails and not mid.blur and not mid.shimmer, "MEDIUM reads nothing back")
	assert_true(high.blur and high.shimmer and high.nitro_light, "HIGH has it all")

func test_reduced_motion_keeps_the_picture_still() -> void:
	var b := _budget("HIGH", true)
	assert_true(b.streaks == 0.0 and not b.blur and not b.shimmer and b.wind == 0.0 and b.kick == 0.0 and not b.slowmo)

func test_streaks_only_at_speed_and_never_in_the_middle() -> void:
	var o := RedlineSpeedOverlay.new()
	add_child(o)
	var b := _budget("HIGH")
	o.show_speed(0.0, 0.0, 10.0, b, RedlineFx.TUNING, 0.016)
	assert_false(o.streaks.visible or o.blur.visible, "slow: nothing drawn")
	o.show_speed(1.0, 0.0, 80.0, b, RedlineFx.TUNING, 0.016)
	assert_true(o.streaks.visible and o.blur.visible)
	var uv: PackedVector2Array = o.streaks.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	for p in uv:
		assert_gt(p.distance_to(RedlineSpeedOverlay.CENTER), RedlineSpeedOverlay.HOLE - 0.001, "a hole in the middle")
	o.queue_free()

func test_rings_never_grow() -> void:
	var s := _session()
	var fx := s.redline_fx
	var kids := fx.get_child_count()
	var cap := fx.puffs.capacity()
	for i in cap * 3:
		fx.puffs.emit(Vector3.ZERO, Vector3.UP, 1.0, Vector2.ONE, 0.0, 1.0, Color.WHITE)
		fx.sparks.emit(Vector3.ZERO, Vector3.UP, 0.4, Vector2.ONE, 0.0, 1.0, Color.WHITE)
	assert_eq(fx.puffs.capacity(), cap)
	assert_eq(fx.puffs.multimesh.visible_instance_count, cap)
	assert_eq(fx.get_child_count(), kids, "no nodes made")
	for i in 90:
		fx.puffs.tick(1.0 / 60.0)
	assert_false(fx.puffs.visible, "everything faded: not drawn")
	s.queue_free()

func test_a_drift_smokes_and_marks_the_road() -> void:
	var s := _session()
	var fx := s.redline_fx
	var c := fx.my_car()
	var car := c.car as RedlineCar
	await get_tree().physics_frame
	car.set_physics_process(false)
	fx.set_physics_process(false)
	c.drive.speed = 40.0
	c.drive.slip = 0.5
	c.drive.drifting = true
	c.drive.grounded = true
	for i in 30:
		c.prev_xform = Transform3D(Basis.IDENTITY, Vector3(0, 0, -i * 0.66))
		c.last_xform = Transform3D(Basis.IDENTITY, Vector3(0, 0, -(i + 1) * 0.66))
		fx._throw(c, null, 1.0 / 60.0)
	assert_gt(fx.puffs.emitted, 10, "tyre smoke")
	assert_gt(fx.skid_count, 20, "two lines of rubber")
	var before := fx.skid_count
	c.drive.slip = 0.0
	c.drive.drifting = false
	fx._throw(c, null, 1.0 / 60.0)
	assert_eq(fx.skid_count, before, "straight: no marks")
	s.queue_free()

func test_wet_road_sprays() -> void:
	var s := _session()
	var fx := s.redline_fx
	var c := fx.my_car()
	c.drive.speed = 60.0
	c.drive.grounded = true
	s.arena.wetness = 0.0
	for i in 20:
		fx._throw(c, null, 1.0 / 60.0)
	assert_eq(fx.puffs.emitted, 0, "dry: nothing")
	s.arena.wetness = 0.9
	for i in 20:
		fx._throw(c, null, 1.0 / 60.0)
	assert_gt(fx.puffs.emitted, 10, "wet: a rooster tail")
	s.queue_free()

func test_nitro_lights_the_exhaust_and_buzzes() -> void:
	var s := _session()
	var fx := s.redline_fx
	var c := fx.my_car()
	var car := c.car as RedlineCar
	fx._process(0.016)
	assert_false(c.flames[0].visible, "off")
	car.nitro_active = true
	for i in 20:
		fx._process(1.0 / 60.0)
	assert_true(c.flames[0].visible, "flame at the exhaust")
	assert_near(c.burn, 1.0, 0.001)
	assert_gt(fx.haptics, 0, "felt in the hand")
	car.nitro_active = false
	for i in 40:
		fx._process(1.0 / 60.0)
	assert_false(c.flames[0].visible, "out: no draw call left")
	s.queue_free()

func test_own_headlights_at_night_only() -> void:
	var s := _session({"track": "neon_bay"})
	var fx := s.redline_fx
	var c := fx.my_car()
	c.hint = 0
	for i in 60:
		fx._process(1.0 / 60.0)
	assert_true(c.lights.beam.visible, "night: a pool on the road")
	assert_true((fx.cars[1] as RedlineCarFx).lights == null, "nobody else has one")
	s.queue_free()
	s = _session({"track": "costa_alta"})
	fx = s.redline_fx
	c = fx.my_car()
	c.hint = 0
	for i in 60:
		fx._process(1.0 / 60.0)
	assert_false(c.lights.beam.visible, "daylight: off")
	var t := s.arena as RedlineTrack
	c.hint = t.path.index_at(700.0)
	for i in 60:
		fx._process(1.0 / 60.0)
	assert_true(c.lights.beam.visible, "on in the tunnel")
	var worn: Color = (c.car.visual as RedlineCarVisual).body_color()
	assert_eq(c.lights.wash_tint(), worn, "lamps light the paint in its own colour, never as a grey film")
	s.arena.wetness = 1.0
	assert_true(fx.covered(c), "and the road is dry in there")
	var skin := (c.car.visual as RedlineCarVisual)
	for level in 3:
		assert_eq(skin.lod_body(level).get_instance_shader_parameter(&"roof"), 1.0, "LOD%d mirrors a roof, not the sky" % level)
	c.hint = 0
	for i in 60:
		fx._process(1.0 / 60.0)
	assert_eq(skin.lod_body(0).get_instance_shader_parameter(&"roof"), 0.0, "and the sky again outside")
	s.queue_free()

func test_haptics_follow_the_setting() -> void:
	var s := _session()
	var fx := s.redline_fx
	Prefs.set_value("access", "haptics", 0.5, false)
	fx.buzz(40)
	assert_eq(fx.last_haptic_ms, 20)
	Prefs.set_value("access", "haptics", 0.0, false)
	var n := fx.haptics
	fx.buzz(40)
	assert_eq(fx.haptics, n, "off is off")
	Prefs.set_value("access", "haptics", 1.0, false)
	s.queue_free()

func test_wall_hit_throws_sparks_and_jolts() -> void:
	var s := _session()
	var fx := s.redline_fx
	var car := fx.my_car().car
	car.emit_signal("wall_hit", 20.0)
	assert_gt(fx.sparks.emitted, 5)
	assert_gt(fx.jolt, 0.5)
	assert_eq(fx.sound.impacts, 1)
	s.queue_free()

func test_removed_cars_leave_nothing_behind() -> void:
	var s := _session()
	var fx := s.redline_fx
	s._remove_kart(2)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(fx.cars.has(2))
	s.queue_free()
