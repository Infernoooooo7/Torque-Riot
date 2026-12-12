extends TestCase
## M1-14 / M1-15: touch controls produce InputFrames; layout targets >= 48 dp inside the safe area.

const SIZES := [[Vector2(2400, 1080), Rect2(100, 0, 2200, 1080), 480.0],  # phone with notch
	[Vector2(1280, 720), Rect2(0, 0, 1280, 720), 320.0],
	[Vector2(1920, 1200), Rect2(0, 24, 1920, 1176), 240.0]]  # tablet

var _tc: TouchControls

func before_each() -> void:
	_tc = TouchControls.new()
	_tc.size = Vector2(2400, 1080)
	add_child(_tc)
	_tc.rects = TouchControls.compute_layout(Vector2(2400, 1080), Rect2(0, 0, 2400, 1080), 480.0, 1.0)

func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	_tc.handle_event(e)

func _drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	_tc.handle_event(e)

func _frame() -> InputFrame:
	var f := InputFrame.new()
	_tc.merge_into(f)
	return f

func test_layout_min_size_and_safe_area() -> void:
	for spec: Array in SIZES:
		var vp: Vector2 = spec[0]
		var safe: Rect2 = spec[1]
		var dpi: float = spec[2]
		for scale in [0.6, 1.0, 1.6]:
			var r := TouchControls.compute_layout(vp, safe, dpi, scale)
			var min_px := TouchControls.dp_to_px(48.0, dpi, 1.0) - 0.01
			for b in ["fire", "drift", "rear", "look_back"]:
				var rect: Rect2 = r[b]
				assert_true(rect.size.x >= min_px and rect.size.y >= min_px, "%s >= 48dp at %s x%.1f" % [b, vp, scale])
				assert_true(safe.encloses(rect), "%s inside safe area at %s x%.1f" % [b, vp, scale])
			assert_true(safe.encloses(r["stick_zone"]), "stick zone inside safe area")
			for a in ["fire", "drift", "rear", "look_back"]:
				for b in ["fire", "drift", "rear", "look_back"]:
					if a < b:
						assert_false((r[a] as Rect2).intersects(r[b]), "%s overlaps %s" % [a, b])

func test_stick_drag_up_right_is_throttle_and_steer() -> void:
	var zone: Rect2 = _tc.rects["stick_zone"]
	var c := zone.get_center()
	var radius: float = _tc.rects["stick_radius"]
	_touch(0, c, true)
	_drag(0, c + Vector2(radius, -radius * 2.0))
	var f := _frame()
	assert_gt(f.throttle, 0.5)
	assert_gt(f.steer, 0.2)
	_touch(0, c, false)
	f = _frame()
	assert_eq(f.throttle, 0.0)
	assert_eq(f.steer, 0.0)

func test_multitouch_stick_and_fire_together() -> void:
	var c: Vector2 = (_tc.rects["stick_zone"] as Rect2).get_center()
	_touch(0, c, true)
	_drag(0, c + Vector2(0, -200))
	_touch(1, (_tc.rects["fire"] as Rect2).get_center(), true)
	var f := _frame()
	assert_true(f.fire, "fire held")
	assert_gt(f.throttle, 0.5, "stick still held")
	_touch(1, Vector2.ZERO, false)
	f = _frame()
	assert_false(f.fire)
	assert_gt(f.throttle, 0.5)

func test_drift_and_look_back_held() -> void:
	_touch(2, (_tc.rects["drift"] as Rect2).get_center(), true)
	_touch(3, (_tc.rects["look_back"] as Rect2).get_center(), true)
	var f := _frame()
	assert_true(f.drift and f.look_back)
	_touch(2, Vector2.ZERO, false)
	assert_false(_frame().drift)

func test_rear_toggle_applies_to_one_shot() -> void:
	var rear: Vector2 = (_tc.rects["rear"] as Rect2).get_center()
	var fire: Vector2 = (_tc.rects["fire"] as Rect2).get_center()
	_touch(4, rear, true)
	_touch(4, rear, false)
	assert_true(_frame().rear_modifier, "armed after tap")
	_touch(5, fire, true)
	var f := _frame()
	assert_true(f.fire and f.rear_modifier, "rear fire")
	_touch(5, fire, false)
	_frame()
	assert_false(_frame().rear_modifier, "disarmed after the shot")

func test_touch_outside_controls_ignored() -> void:
	_touch(6, Vector2(1200, 50), true)
	var f := _frame()
	assert_eq(f.to_array(), InputFrame.new().to_array())

func test_stick_deadzone() -> void:
	var c: Vector2 = (_tc.rects["stick_zone"] as Rect2).get_center()
	var radius: float = _tc.rects["stick_radius"]
	_touch(0, c, true)
	_drag(0, c + Vector2(radius * 0.08, -radius * 0.08))
	var f := _frame()
	assert_eq(f.throttle, 0.0, "resting thumb reads as zero")
	assert_eq(f.steer, 0.0)
	_drag(0, c + Vector2(0, -radius))
	assert_near(_frame().throttle, 1.0, 0.001, "full deflection still reaches 1")

func test_real_input_path() -> void:
	# Through Viewport.push_input -> TouchControls._input (as on device), not handle_event() directly.
	var fire: Vector2 = (_tc.rects["fire"] as Rect2).get_center()
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = fire
	e.pressed = true
	get_viewport().push_input(e, true)  # viewport-local coords (headless window is 0x0)
	await get_tree().process_frame
	assert_true(_frame().fire, "fire pressed via the viewport input path")
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = fire
	up.pressed = false
	get_viewport().push_input(up, true)
	await get_tree().process_frame
	assert_false(_frame().fire)
