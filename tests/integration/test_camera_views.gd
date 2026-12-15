extends TestCase
## 1.0.15: three camera views, picked in Settings > Controls (C / gamepad Back cycles them in a match):
## the usual chase cam, a far chase cam that shows more of the road, and a hood cam that sits on the
## car's bonnet facing where the car points (look-back turns it to face out of the tail).

func _init() -> void:
	timeout_s = 120.0

func _setup(view: String) -> Array:
	var s := CombatHarness.session(self)
	var kart_id := s.host_add_kart(1, "Me", Vector3(0, 0.5, 0), 0.0)
	CombatHarness.script_local_input(s)
	var kart := s.karts[kart_id] as Kart
	var cam := KartCamera.new()
	s.add_child(cam)
	cam.follow(kart)
	cam.set_view(view)
	await physics_frames(30)
	return [s, kart, cam, kart_id]

func test_views_are_offered_and_chase_is_the_default() -> void:
	assert_eq(KartCamera.VIEWS, PackedStringArray(["chase", "far", "hood"]))
	assert_eq(str(Prefs.DEFAULTS.sections["access"]["camera_view"]), "chase")

func test_hood_cam_sits_on_the_bonnet_facing_forward() -> void:
	var r: Array = await _setup("hood")
	var s: MatchSession = r[0]
	var kart: Kart = r[1]
	var cam: KartCamera = r[2]
	var lens := cam.lens()
	var hood: Vector3 = Prefs.GARAGE.CARS.hoods[kart.visual.car_index]
	var want := kart.visual.global_transform * (hood + Vector3(0, kart.tuning.cam_hood_up, kart.tuning.cam_hood_back))
	assert_lt(lens.global_position.distance_to(want), 0.3, "on the bonnet (%s vs %s)" % [lens.global_position, want])
	var looking := -lens.global_basis.z
	assert_gt(Vector3(looking.x, 0, looking.z).normalized().dot(kart.forward_dir()), 0.95, "facing where the car points")
	s.host_set_frame(r[3], InputFrame.make(0.0, 0.0, false, false, false, true))  # look back
	await physics_frames(10)
	looking = -lens.global_basis.z
	assert_lt(Vector3(looking.x, 0, looking.z).normalized().dot(kart.forward_dir()), -0.95, "look-back faces out of the tail")
	s.queue_free()

func test_far_chase_shows_more_than_the_chase_cam() -> void:
	var near: Array = await _setup("chase")
	var d_near := (near[2] as KartCamera).lens().global_position.distance_to((near[1] as Kart).get_kart_position())
	(near[0] as MatchSession).queue_free()
	var far: Array = await _setup("far")
	var d_far := (far[2] as KartCamera).lens().global_position.distance_to((far[1] as Kart).get_kart_position())
	assert_gt(d_far, d_near + 1.5, "further back (%.1f vs %.1f m)" % [d_far, d_near])
	(far[0] as MatchSession).queue_free()

func test_settings_and_the_camera_key_change_the_view_live() -> void:
	var before := str(Prefs.get_value("access", "camera_view"))
	var r: Array = await _setup(before)
	var cam: KartCamera = r[2]
	Prefs.set_value("access", "camera_view", "hood")
	assert_eq(cam.view, "hood", "picked up from Settings")
	var ev := InputEventAction.new()
	ev.action = "camera"
	ev.pressed = true
	cam._unhandled_input(ev)
	assert_eq(str(Prefs.get_value("access", "camera_view")), "chase", "C cycles hood -> chase")
	assert_eq(cam.view, "chase")
	assert_true(InputMap.has_action("camera"), "a camera action (C, gamepad Back)")
	var st: Control = load("res://src/ui/settings.tscn").instantiate()
	add_child(st)
	st.show_tab("Controls")
	await get_tree().process_frame
	var opt := st.find_child("CameraView", true, false) as OptionButton
	assert_true(opt != null, "Settings > Controls has a Camera choice")
	opt.item_selected.emit(1)
	assert_eq(str(Prefs.get_value("access", "camera_view")), "far")
	st.queue_free()
	Prefs.set_value("access", "camera_view", before)
	(r[0] as MatchSession).queue_free()
