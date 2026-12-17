extends TestCase
## PHOTO-MODE (post-1.0): Pause > Photo freezes an offline match, hides the HUD and touch controls,
## and gives a free orbit camera around your car with exposure, depth of field and PNG capture.
## Hidden in LAN matches (the host simulation never pauses for one player).

const SETTLE_TICKS := 30
const HOLD_TICKS := 20
const DRAG_PX := 40.0

var _session: MatchSession

func after_each() -> void:
	Input.action_release("throttle")
	get_tree().paused = false
	if _session != null and is_instance_valid(_session):
		_session.queue_free()
	_session = null
	await get_tree().process_frame

func _practice() -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": "scrap_brawl", "bots": 0, "seed": 9}, {1: {"name": "Me"}})
	s.create_presentation(true)
	_session = s
	return s

## Headless runs build no chase camera; add one like a real match does (spawn setup).
func _chase_cam(s: MatchSession) -> KartCamera:
	var cam := KartCamera.new()
	s.add_child(cam)
	cam.follow(s.karts[s.local_kart_id])
	return cam

func _kart(s: MatchSession) -> Kart:
	return s.karts[s.local_kart_id]

func _press(root: Node, node_name: String) -> void:
	var b := root.find_child(node_name, true, false) as BaseButton
	assert_true(b != null and b.is_visible_in_tree(), node_name + " shown")
	if b != null:
		b.pressed.emit()

## Pause button -> Pause menu -> Photo.
func _enter_photo(s: MatchSession) -> PhotoMode:
	s.hud.pause_button.pressed.emit()
	await get_tree().process_frame
	var pause: Screen = s.hud.pause_menu
	assert_true(pause != null and is_instance_valid(pause), "pause menu open")
	_press(pause, "Photo")
	await get_tree().process_frame
	await get_tree().process_frame
	return s.hud.photo

func _drag(from: Vector2, by: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = from
	get_viewport().push_input(down)
	var steps := 4
	for i in steps:
		var m := InputEventMouseMotion.new()
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		m.relative = by / steps
		m.position = from + by * float(i + 1) / steps
		get_viewport().push_input(m)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = from + by
	get_viewport().push_input(up)

func _wheel(button: MouseButton, times: int) -> void:
	for i in times:
		var w := InputEventMouseButton.new()
		w.button_index = button
		w.pressed = true
		w.position = get_viewport().get_visible_rect().size * 0.5
		get_viewport().push_input(w)

func test_enter_hides_hud_and_freezes_the_match() -> void:
	var s := _practice()
	var cam := _chase_cam(s)
	await physics_frames(SETTLE_TICKS)
	var photo := await _enter_photo(s)
	assert_true(photo != null and is_instance_valid(photo), "photo mode open")
	assert_false(s.hud.pause_menu != null and is_instance_valid(s.hud.pause_menu) and s.hud.pause_menu.is_inside_tree(), "pause menu closed")
	assert_false(s.hud.visible, "HUD hidden")
	assert_false(s.hud.touch.is_visible_in_tree(), "touch controls hidden")
	assert_true(photo.overlay.is_visible_in_tree(), "photo overlay shown")
	assert_true(get_tree().paused, "match paused")
	assert_true(get_viewport().get_camera_3d() == photo.camera, "the orbit camera is live")
	assert_true(cam.lens() != get_viewport().get_camera_3d(), "chase cam off")
	var before := _kart(s).get_kart_position()
	var tick := s.tick
	Input.action_press("throttle")
	await physics_frames(HOLD_TICKS)
	assert_lt(_kart(s).get_kart_position().distance_to(before), 0.001, "car frozen under throttle")
	assert_eq(s.tick, tick, "host simulation not ticking")

func test_orbit_and_zoom_clamp() -> void:
	var s := _practice()
	_chase_cam(s)
	await physics_frames(SETTLE_TICKS)
	var photo := await _enter_photo(s)
	_press(photo, "PhotoHide")  # drags go to the camera, not the panel
	await get_tree().process_frame
	assert_false(photo.overlay.visible, "overlay hidden")
	var t0 := photo.camera.global_transform
	var mid := get_viewport().get_visible_rect().size * 0.5
	_drag(mid, Vector2(DRAG_PX, 0.0))
	await get_tree().process_frame
	assert_gt(photo.camera.global_transform.origin.distance_to(t0.origin), 0.1, "drag orbits the camera")
	assert_false(photo.overlay.visible, "a drag is not a tap")
	var car := _kart(s).get_kart_position()
	_drag(mid, Vector2(0.0, 2000.0))  # far down: pitch clamps
	_drag(mid, Vector2(0.0, -4000.0))  # far up: pitch clamps the other way
	await get_tree().process_frame
	assert_near(photo.pitch_deg(), PhotoMode.MIN_PITCH_DEG, 0.01, "pitch clamped low")
	assert_gt(photo.camera.global_position.y, car.y, "never below the ground")
	_wheel(MOUSE_BUTTON_WHEEL_UP, 60)
	await get_tree().process_frame
	assert_near(photo.distance, PhotoMode.MIN_DISTANCE, 0.01, "zoom in clamps")
	assert_near(photo.camera.global_position.distance_to(photo.focus_point()), PhotoMode.MIN_DISTANCE, 0.05, "camera at the clamped distance")
	_wheel(MOUSE_BUTTON_WHEEL_DOWN, 60)
	await get_tree().process_frame
	assert_near(photo.distance, PhotoMode.MAX_DISTANCE, 0.01, "zoom out clamps")
	# A tap anywhere brings the overlay back.
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.position = mid
	tap.pressed = true
	get_viewport().push_input(tap)
	var rel := tap.duplicate() as InputEventMouseButton
	rel.pressed = false
	get_viewport().push_input(rel)
	await get_tree().process_frame
	assert_true(photo.overlay.visible, "tap shows the overlay again")

func test_pinch_zooms() -> void:
	var s := _practice()
	await physics_frames(SETTLE_TICKS)
	var photo := await _enter_photo(s)
	_press(photo, "PhotoHide")
	var d0 := photo.distance
	var a := InputEventScreenTouch.new()
	a.index = 0
	a.pressed = true
	a.position = Vector2(10, 30)
	get_viewport().push_input(a)
	var b := InputEventScreenTouch.new()
	b.index = 1
	b.pressed = true
	b.position = Vector2(50, 30)
	get_viewport().push_input(b)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = Vector2(90, 30)  # fingers apart: zoom in
	drag.relative = Vector2(40, 0)
	get_viewport().push_input(drag)
	await get_tree().process_frame
	assert_lt(photo.distance, d0 - 0.1, "pinch out zooms in")

func test_exposure_and_depth_of_field() -> void:
	var s := _practice()
	await physics_frames(SETTLE_TICKS)
	var photo := await _enter_photo(s)
	var attrs := photo.camera.attributes as CameraAttributesPractical
	assert_true(attrs != null, "camera has practical attributes")
	var slider := photo.find_child("PhotoExposure", true, false) as Range
	slider.value = 1.0  # +1 stop
	assert_near(attrs.exposure_multiplier, 2.0, 0.001, "exposure +1 EV doubles")
	var dof := photo.find_child("PhotoDof", true, false) as BaseButton
	assert_false(attrs.dof_blur_far_enabled, "DoF off by default")
	dof.button_pressed = true
	assert_true(attrs.dof_blur_far_enabled and attrs.dof_blur_near_enabled, "DoF toggle on")
	assert_gt(attrs.dof_blur_far_distance, photo.distance - 0.01, "far blur starts behind the car")

func test_dof_holds_msaa_off_and_gives_it_back() -> void:
	var vp := get_viewport()
	var msaa := vp.msaa_3d
	var ssaa := vp.screen_space_aa
	vp.msaa_3d = Viewport.MSAA_2X  # a MEDIUM+ preset
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	var s := _practice()
	await physics_frames(SETTLE_TICKS)
	var photo := await _enter_photo(s)
	var dof := photo.find_child("PhotoDof", true, false) as BaseButton
	dof.button_pressed = true
	assert_eq(vp.msaa_3d, Viewport.MSAA_DISABLED, "MSAA off under DoF (Mobile DoF blurs everything with it)")
	assert_eq(vp.screen_space_aa, Viewport.SCREEN_SPACE_AA_FXAA, "FXAA instead")
	dof.button_pressed = false
	assert_eq(vp.msaa_3d, Viewport.MSAA_2X, "DoF off: MSAA back")
	dof.button_pressed = true
	_press(photo, "PhotoExit")
	await get_tree().process_frame
	assert_eq(vp.msaa_3d, Viewport.MSAA_2X, "Exit: MSAA back")
	assert_eq(vp.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED, "Exit: FXAA setting back")
	vp.msaa_3d = msaa
	vp.screen_space_aa = ssaa

func test_capture_writes_png_without_overlay() -> void:
	var s := _practice()
	await physics_frames(SETTLE_TICKS)
	var photo := await _enter_photo(s)
	var got: Array[String] = []
	photo.captured.connect(func(p: String) -> void: got.append(p))
	_press(photo, "PhotoCapture")
	for i in 6:
		await get_tree().process_frame
	assert_eq(got.size(), 1, "one capture")
	if got.is_empty():
		return
	var path := got[0]
	assert_true(path.begins_with("user://photos/torque_riot_") and path.ends_with(".png"), path)
	assert_true(FileAccess.file_exists(path), "PNG written")
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	assert_true(img != null and not img.is_empty(), "file is a readable PNG")
	assert_true(photo.overlay.visible, "overlay back after the shot")
	var toast := photo.find_child("PhotoToast", true, false) as Label
	assert_true(toast.visible and toast.text.contains(path.get_file()), "toast names the file")
	assert_eq(PhotoMode.last_saved_path, path, "phone report: last capture recorded")
	assert_eq(PhotoMode.last_public_path, "", "phone report: no Pictures copy off Android")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func test_exit_restores_hud_camera_and_driving() -> void:
	var s := _practice()
	var cam := _chase_cam(s)
	await physics_frames(SETTLE_TICKS)
	var cam_t := cam.lens().global_transform
	var photo := await _enter_photo(s)
	_drag(get_viewport().get_visible_rect().size * 0.5, Vector2(DRAG_PX, 0.0))
	_press(photo, "PhotoExit")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(is_instance_valid(photo) and photo.is_inside_tree(), "photo mode closed")
	assert_true(s.hud.photo == null, "HUD forgot it")
	assert_true(s.hud.visible, "HUD back")
	assert_true(s.hud.touch.is_visible_in_tree(), "touch controls back")
	assert_false(get_tree().paused, "match running again")
	assert_true(get_viewport().get_camera_3d() == cam.lens(), "chase cam live again")
	assert_true(cam.lens().global_transform.is_equal_approx(cam_t), "chase cam where it was")
	var before := _kart(s).get_kart_position()
	Input.action_press("throttle")
	await physics_frames(HOLD_TICKS)
	assert_gt(_kart(s).get_kart_position().distance_to(before), 0.2, "car drives under throttle again")

func test_escape_leaves_photo_mode() -> void:
	var s := _practice()
	await physics_frames(SETTLE_TICKS)
	var photo := await _enter_photo(s)
	var esc := InputEventAction.new()
	esc.action = "pause"
	esc.pressed = true
	get_viewport().push_input(esc)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(is_instance_valid(photo) and photo.is_inside_tree(), "Esc closes photo mode")
	assert_false(s.hud.pause_menu != null and is_instance_valid(s.hud.pause_menu) and s.hud.pause_menu.is_inside_tree(), "and does not reopen Pause")
	assert_false(get_tree().paused, "running again")

func test_no_photo_button_in_lan_pause() -> void:
	var p: Screen = load("res://src/ui/pause_menu.tscn").instantiate()
	p.set("lan", true)
	add_child(p)
	await get_tree().process_frame
	assert_true(p.find_child("Resume", true, false) != null, "LAN pause menu built")
	assert_true(p.find_child("Photo", true, false) == null, "no Photo in a LAN match")
	p.queue_free()
	await get_tree().process_frame
	var o: Screen = load("res://src/ui/pause_menu.tscn").instantiate()
	add_child(o)
	await get_tree().process_frame
	assert_true(o.find_child("Photo", true, false) != null, "Photo offered offline")
	o.queue_free()
	get_tree().paused = false

func test_hud_refuses_photo_mode_online() -> void:
	var s := _practice()
	await physics_frames(2)
	assert_true(s.hud.can_open_photo(), "offline: allowed")
	assert_false(s.hud.can_open_photo(Net.State.HOSTING), "hosting a LAN match: refused")
	assert_false(s.hud.can_open_photo(Net.State.IN_MATCH), "LAN client: refused")
