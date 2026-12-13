extends TestCase
## M5-09: F3 / three-finger tap toggles an overlay with FPS, frame time and draw calls.

func test_f3_and_three_finger_tap_toggle() -> void:
	var o := DebugOverlay.new()
	add_child(o)
	assert_false(o.visible)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_F3
	k.pressed = true
	o._input(k)
	assert_true(o.visible, "F3 shows it")
	for i in 3:
		var t := InputEventScreenTouch.new()
		t.index = i
		t.pressed = true
		o._input(t)
	assert_false(o.visible, "three-finger tap hides it")

func test_stats_text_has_fps_frame_time_draw_calls() -> void:
	var o := DebugOverlay.new()
	add_child(o)
	var text := o.stats_text()
	assert_true(text.contains("FPS") and text.contains("frame") and text.contains("draw calls"), text)
