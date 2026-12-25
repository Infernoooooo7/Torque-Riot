extends TestCase
## Graphics brief, effect 12: one flat surface at a time mirrors cars and large scenery through a second camera under
## it: RIOT's wet ground, REDLINE's lakes. HIGH and up; below that the reflection probe and the baked fronts stay.

func _init() -> void:
	timeout_s = 240.0

func before_each() -> void:
	GreyboxArena.force_dressing = true
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("HIGH")

func after_each() -> void:
	GreyboxArena.force_dressing = false
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("MEDIUM")

func _eye(from: Vector3, to: Vector3) -> Camera3D:
	var c := Camera3D.new()
	add_child(c)
	c.look_at_from_position(from, to)
	c.make_current()
	return c

func _yard(id: String) -> GreyboxArena:
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	a.theme_id = id
	add_child(a)
	return a

func _mirror(a: Node) -> FlatMirror:
	return a.find_child("FlatMirror", false, false) as FlatMirror

func test_the_second_camera_sees_what_the_first_sees_in_the_floor() -> void:
	var eye := _eye(Vector3(4, 3, 20), Vector3(-6, 1, -10))
	eye.v_offset = 0.2
	var a := _yard("neon")
	await physics_frames(3)
	var m := _mirror(a)
	assert_true(m.active(), "neon's ground is wet")
	var cam := m.view.get_camera_3d()
	var big := eye.get_viewport().get_visible_rect().size
	var small := Vector2(m.view.size)
	for p: Vector3 in [Vector3(-3, 1.5, -4), Vector3(-9, 4, -20), Vector3(0, 0.0, 5)]:
		var in_floor := eye.unproject_position(p * Vector3(1, -1, 1)) / big
		var seen := cam.unproject_position(p) / small
		assert_near(seen.x, in_floor.x, 0.01, str(p))
		assert_near(seen.y, 1.0 - in_floor.y, 0.01, "upside down: " + str(p))
	assert_gt(cam.global_basis.determinant(), 0.0, "no face is turned inside out")
	var share := small.x / float(get_window().size.x)
	assert_true(share >= 0.25 and share <= 0.5, "a quarter to half the size: %.2f" % share)
	a.free()
	eye.free()

func test_only_cars_and_cover_no_shadows_no_film() -> void:
	var eye := _eye(Vector3(4, 3, 20), Vector3(-6, 1, -10))
	var car := KartVisual.new()
	add_child(car)
	car.setup_preview()
	var a := _yard("neon")
	await physics_frames(20)
	var m := _mirror(a)
	var cam := m.view.get_camera_3d()
	assert_eq(cam.cull_mask, FlatMirror.LAYER)
	var body := 0
	for g in car.find_children("*", "MeshInstance3D", true, false):
		body += int((g as MeshInstance3D).layers & FlatMirror.LAYER != 0)
		assert_true((g as MeshInstance3D).layers & 1 != 0, "still seen from above")
	assert_gt(body, 0, "cars")
	var cover := 0
	for b in ThemeKit.bodies(a, "Container"):
		for g in b.find_children("*", "MeshInstance3D", true, false):
			cover += int((g as MeshInstance3D).layers & FlatMirror.LAYER != 0)
	assert_gt(cover, 3, "cover")
	for g in (a.find_child("Floor", true, false) as Node).find_children("*", "MeshInstance3D", true, false):
		assert_eq((g as MeshInstance3D).layers & FlatMirror.LAYER, 0, "never the floor itself")
	assert_eq(a._moon.shadow_caster_mask & FlatMirror.LAYER, 0, "the sun has nothing to cast there")
	assert_eq(m.view.positional_shadow_atlas_size, 0)
	assert_false(cam.environment.glow_enabled or cam.environment.adjustment_enabled)
	assert_eq(cam.environment.tonemap_mode, Environment.TONE_MAPPER_LINEAR)
	assert_true(a._env.glow_enabled, "the world keeps its own")
	a.free()
	car.free()
	eye.free()

func test_dry_ground_and_low_graphics_cost_nothing() -> void:
	var eye := _eye(Vector3(4, 3, 20), Vector3(-6, 1, -10))
	var a := _yard("jungle")
	await physics_frames(3)
	var m := _mirror(a)
	assert_false(m.active(), "dry")
	a.set_rain(true, 0.9)
	await physics_frames(3)
	assert_true(m.active(), "rain")
	assert_eq(m.view.render_target_update_mode, SubViewport.UPDATE_ALWAYS)
	for p in ["MEDIUM", "LOW"]:
		GraphicsSettings.set_preset(p)
		await physics_frames(3)
		assert_false(m.active(), p)
		assert_eq(m.view.render_target_update_mode, SubViewport.UPDATE_DISABLED, p)
		assert_eq(a._floor_mat.get_shader_parameter("flat_on"), 0.0, p)
	a.free()
	eye.free()

func test_a_lake_mirrors_the_mountains_while_it_is_seen() -> void:
	var t := Redline.make_arena({"track": "glacier_pass", "time": RedlineTime.OWN}) as RedlineTrack
	add_child(t)
	var lake := t.find_child("Lake", true, false) as MeshInstance3D
	var mid := lake.global_transform * lake.get_aabb().get_center()
	var eye := _eye(mid + Vector3(0, 12, 220), mid)
	await physics_frames(3)
	var m := _mirror(t)
	assert_true(m.active(), "in sight")
	var n := 0
	for g in t.world.root.find_children("*", "MeshInstance3D", true, false):
		n += int((g as MeshInstance3D).layers & FlatMirror.LAYER != 0)
	assert_gt(n, 5, "land and peaks")
	assert_lt(n, 100, "large scenery only")
	assert_eq(lake.layers & FlatMirror.LAYER, 0)
	eye.look_at_from_position(mid + Vector3(0, 12, 220), mid + Vector3(0, 12, 600))
	await physics_frames(3)
	assert_false(m.active(), "behind the driver")
	t.free()
	eye.free()

func test_it_is_the_first_thing_a_slow_phone_gives_up() -> void:
	var set_: GraphicsPresetSet = load("res://data/graphics_presets.tres")
	assert_eq(set_.relief[0], {"flat_mirror": false})
	for id in ["LOW", "MEDIUM"]:
		assert_false(set_.find(id).flat_mirror, id)
	for id in ["HIGH", "ULTRA"]:
		assert_true(set_.find(id).flat_mirror, id)
