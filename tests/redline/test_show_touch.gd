extends TestCase
## REDLINE-SHOW-TOUCH: the thumb layout makes the right InputFrames (auto gas, nitro, drift, brake).

const SAFE := Rect2(100, 0, 2200, 1080)
const DPI := 420.0

var _t: RedlineTouch

func before_each() -> void:
	pass

func _make() -> RedlineTouch:
	_t = RedlineTouch.new()
	_t.size = Vector2(2400, 1080)
	add_child(_t)
	_t.rects = RedlineTouch.layout_for(SAFE, DPI, 1.0)
	return _t

func _press(index: int, pos: Vector2, down: bool = true) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = down
	_t.handle_event(e)

func _drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	_t.handle_event(e)

func _center(b: String) -> Vector2:
	return (_t.rects[b] as Rect2).get_center()

func _frame(throttle: float = 0.0) -> InputFrame:
	var f := InputFrame.make(throttle)
	_t.merge_into(f)
	return f

func test_layout_fits_every_phone() -> void:
	for spec: Array in [[SAFE, 480.0], [Rect2(0, 0, 1280, 720), 267.0], [Rect2(0, 24, 1920, 1176), 240.0], [Rect2(0, 0, 1000, 480), 320.0]]:
		for s: float in [0.6, 1.0, 1.5]:
			var r := RedlineTouch.layout_for(spec[0], spec[1], s)
			for b in RedlineTouch.NAMES:
				var q: Rect2 = r[b]
				assert_true((spec[0] as Rect2).encloses(q), "%s inside %s" % [b, spec])
				assert_true(q.size.x >= TouchControls.dp_to_px(48.0, spec[1], 1.0) - 0.01, "%s is a thumb wide" % b)
				for o in RedlineTouch.NAMES:
					assert_true(o == b or not q.intersects(r[o]), "%s and %s apart" % [b, o])
			assert_true((r["fire"] as Rect2).size.x > (r["drift"] as Rect2).size.x, "nitro is the big one")

func test_the_gas_is_automatic_once_the_lights_are_out() -> void:
	_make()
	assert_eq(_frame().throttle, 0.0, "nobody creeps off the grid")
	_t.racing = true
	assert_eq(_frame().throttle, 1.0, "racing: full gas without a finger down")
	assert_eq(_frame(-1.0).throttle, -1.0, "a held brake key still brakes")
	_t.auto_throttle = false
	assert_eq(_frame().throttle, 0.0, "switched off: no gas by itself")

func test_nitro_on_the_grid_revs_for_a_perfect_start() -> void:
	_make()
	_press(1, _center("fire"))
	assert_eq(_frame().throttle, 1.0, "holding NITRO holds the gas while the lights are red")

func test_buttons_reach_the_frame() -> void:
	_make()
	_t.racing = true
	_press(1, _center("fire"))
	_press(2, _center("drift"))
	var f := _frame()
	assert_true(f.fire and f.drift, "nitro and drift together")
	assert_false(f.rear_modifier or f.look_back, "no kart battle buttons")
	_press(1, Vector2.ZERO, false)
	_press(2, Vector2.ZERO, false)
	f = _frame()
	assert_false(f.fire or f.drift, "released")
	_press(3, _center("brake"))
	assert_eq(_frame().throttle, -1.0, "brake beats the automatic gas")

func test_a_quick_nitro_tap_is_not_lost() -> void:
	_make()
	_press(1, _center("fire"))
	_press(1, _center("fire"), false)
	assert_true(_frame().fire, "a tap between two ticks reaches one frame")
	assert_false(_frame().fire, "and only one")

## 2.0.2 (owner: the floating stick is "weird to use ... it should be fixed not floating").
func test_arrows_stay_put_and_steer() -> void:
	_make()
	_t.racing = true
	assert_true(_t.button_names().has("left") and _t.button_names().has("right"), "arrows are the default")
	var was := [_t.rects["left"], _t.rects["right"]]
	_press(0, _center("left"))
	assert_eq(_frame().steer, -1.0, "left")
	assert_eq(_frame().throttle, 1.0, "still on the gas")
	_drag(0, _center("right"))
	assert_eq(_frame().steer, 1.0, "the thumb slides across without lifting")
	_press(0, _center("right"), false)
	assert_eq(_frame().steer, 0.0, "let go: straight on")
	_press(0, _center("left"))
	_press(1, _center("right"))
	assert_eq(_frame().steer, 0.0, "both: straight on")
	assert_eq([_t.rects["left"], _t.rects["right"]], was, "nothing moved")
	_press(0, Vector2.ZERO, false)
	_press(1, Vector2.ZERO, false)
	_press(0, (_t.rects["stick_zone"] as Rect2).position + Vector2(4, 4))
	assert_eq(_t.get("_stick_index"), -1, "no stick pops up under the thumb")

func test_sliding_off_the_arrows_keeps_steering_until_the_thumb_lifts() -> void:
	_make()
	_press(0, _center("right"))
	_drag(0, _center("right") + Vector2(0, -(_t.rects["right"] as Rect2).size.y))
	assert_eq(_frame().steer, 1.0, "a thumb that drifts up in a long bend still steers")
	_press(0, Vector2.ZERO, false)
	assert_eq(_frame().steer, 0.0)

func test_left_handed_arrows_keep_their_order() -> void:
	_make()
	_t.custom = {"left_handed": true}
	_t.relayout()
	assert_lt(_center("left").x, _center("right").x, "left is left of right in the mirror too")
	assert_gt(_center("left").x, _center("fire").x, "and they swapped sides with NITRO")

func test_a_gas_button_when_the_gas_is_yours() -> void:
	_make()
	_t.racing = true
	assert_false(_t.button_names().has("gas"), "automatic gas: no button")
	Prefs.set_value("access", "auto_throttle", false, false)
	assert_true(_t.button_names().has("gas") and _t.rects.has("gas"), "there is one now")
	_press(2, _center("gas"))
	assert_eq(_frame().throttle, 1.0)
	Prefs.set_value("access", "auto_throttle", true, false)

func test_the_stick_steers_and_keeps_the_gas() -> void:
	_make()
	_t.racing = true
	_t.steer_style = "stick"
	var at: Vector2 = (_t.rects["stick_base"] as Rect2).get_center()
	var r: float = _t.rects["stick_radius"]
	assert_false(_t.button_names().has("left"), "the stick replaces the arrows")
	_press(0, at + Vector2(r * 0.5, 0))
	assert_gt(_frame().steer, 0.1, "its centre is fixed: landing right of it steers right")
	_drag(0, at + Vector2(r, 0))
	var f := _frame()
	assert_near(f.steer, 1.0, 0.01, "full right")
	assert_eq(f.throttle, 1.0, "still on the gas")
	_drag(0, at + Vector2(0, r))
	assert_lt(_frame().throttle, -0.9, "pulled straight back: brake")
	_t.tilt_steering = true
	_drag(0, at + Vector2(-r, 0))
	assert_eq(_frame().steer, 0.0, "with tilt steering the stick doesn't steer")

func test_left_handed_mirror_and_own_saved_layout() -> void:
	_make()
	var r := TouchControls.customise(RedlineTouch.layout_for(SAFE, DPI, 1.0), RedlineTouch.NAMES, SAFE, DPI,
		{"left_handed": true, "buttons": {"drift": {"scale": 1.4}}})
	assert_lt((r["fire"] as Rect2).get_center().x, SAFE.get_center().x, "buttons on the left")
	assert_gt((r["stick_zone"] as Rect2).get_center().x, SAFE.get_center().x, "stick on the right")
	assert_gt((r["drift"] as Rect2).size.x, (_t.rects["drift"] as Rect2).size.x, "my size kept")
	assert_ne(_t.layout_key(), "buttons", "kart battle's layout is not touched")

func test_prefs_switch_auto_gas() -> void:
	_make()
	assert_true(_t.auto_throttle, "on by default")
	Prefs.set_value("access", "auto_throttle", false, false)
	assert_false(_t.auto_throttle, "the setting applies at once")
	Prefs.set_value("access", "auto_throttle", true, false)

func test_the_editor_edits_both_sets() -> void:
	var ed: Screen = load("res://src/ui/touch_layout_editor.tscn").instantiate()
	add_child(ed)
	ed.call("_show_set", 1)
	var t: TouchControls = ed.get("touch")
	assert_true(t is RedlineTouch, "REDLINE's buttons")
	t.selected = "brake"
	t.set_button_scale("brake", 1.3)
	Prefs.set_value("touch", t.layout_key(), t.custom["buttons"], false)
	assert_near(float(Prefs.get_value("touch", "buttons_redline")["brake"]["scale"]), 1.3, 0.001)
	assert_eq(Prefs.get_value("touch", "buttons"), {}, "kart layout unchanged")
	Prefs.set_value("touch", "buttons_redline", {}, false)
	ed.queue_free()
