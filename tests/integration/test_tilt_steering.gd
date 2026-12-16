extends TestCase
## TILT-STEERING: Settings > Controls Steering Stick / Tilt. With Tilt the phone's roll (injected
## gravity source, no real sensor) steers the kart through InputFrames, the touch stick only drives
## and brakes; with Stick nothing changes. Calibrate stores the current roll as neutral.

const TMP := "user://test_tilt_steering.cfg"
const LANE_Z := 34.0
const FACE_WEST := PI * 0.5
const G := 9.81
var _old_prefs_path: String
var _g: Vector3 = Vector3.ZERO

func before_each() -> void:
	DirAccess.remove_absolute(TMP)
	_old_prefs_path = Prefs.save_path
	Prefs.save_path = TMP
	Prefs.load_prefs()
	Prefs.apply_all()
	_g = reading(0.0)
	TiltSteer.gravity_override = func() -> Vector3: return _g

func after_each() -> void:
	TiltSteer.gravity_override = Callable()
	DirAccess.remove_absolute(TMP)
	Prefs.save_path = _old_prefs_path
	Prefs.load_prefs()
	Prefs.apply_all()

## Landscape phone reclined 40°, rolled `roll_deg` (right edge down = positive).
static func reading(roll_deg: float) -> Vector3:
	var r := deg_to_rad(roll_deg)
	var p := deg_to_rad(40.0)
	return Vector3(-G * sin(r), G * cos(r) * cos(p), G * cos(r) * sin(p))

func _touch(tc: TouchControls, index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	tc.handle_event(e)

func _drag(tc: TouchControls, index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	tc.handle_event(e)

## Hold the stick at `dir` (x right, y down in screen space; length 1 = the rim).
func _hold_stick(tc: TouchControls, dir: Vector2) -> void:
	var c := (tc.rects["stick_zone"] as Rect2).get_center()
	var radius: float = tc.rects["stick_radius"]
	_touch(tc, 0, c, true)
	_drag(tc, 0, c + dir * radius)

func _session() -> Array:
	var s := CombatHarness.session(self)
	var me := s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), FACE_WEST)
	var hud := s.create_presentation(true)
	await physics_frames(20)
	return [s, s.karts[me], hud.touch]

func test_tilt_right_steers_right_and_stick_x_is_ignored() -> void:
	Prefs.set_value("access", "steering", "tilt")
	var parts: Array = await _session()
	var s: MatchSession = parts[0]
	var kart: Kart = parts[1]
	var tc: TouchControls = parts[2]
	_hold_stick(tc, Vector2(-1.0, 0.0))  # stick hard LEFT: must not steer
	_g = reading(20.0)  # phone rolled right
	await physics_frames(10)
	var h0 := kart.get_heading()
	await physics_frames(40)
	var f := kart.get_input()
	assert_gt(f.steer, 0.5, "tilting right steers right through the InputFrame")
	assert_eq(f.throttle, 1.0, "stick out of its dead zone still drives (auto-gas)")
	assert_lt(angle_difference(h0, kart.get_heading()), -0.2, "the kart turns right (clockwise)")
	_g = reading(-20.0)
	await physics_frames(20)
	assert_lt(kart.get_input().steer, -0.5, "tilting left steers left")
	_g = reading(0.0)
	await physics_frames(20)
	assert_near(kart.get_input().steer, 0.0, 0.01, "level phone, stick still left: straight")
	_drag(tc, 0, (tc.rects["stick_zone"] as Rect2).get_center() + Vector2(0.0, 1.0) * float(tc.rects["stick_radius"]))
	await physics_frames(3)
	assert_lt(kart.get_input().throttle, -0.5, "stick pulled back still brakes / reverses")
	assert_near(kart.get_input().steer, 0.0, 0.01)
	s.queue_free()

func test_stick_mode_ignores_tilt() -> void:
	var parts: Array = await _session()  # default: Stick
	var s: MatchSession = parts[0]
	var kart: Kart = parts[1]
	var tc: TouchControls = parts[2]
	assert_eq(str(Prefs.get_value("access", "steering")), "stick", "Stick is the default")
	_g = reading(25.0)  # a tilted phone does nothing
	_hold_stick(tc, Vector2(-1.0, 0.0))
	await physics_frames(5)
	assert_lt(kart.get_input().steer, -0.9, "the stick steers as before")
	_touch(tc, 0, Vector2.ZERO, false)
	await physics_frames(3)
	assert_eq(kart.get_input().steer, 0.0, "tilt alone never steers")
	s.queue_free()

func test_keyboard_still_steers_with_tilt_on() -> void:
	Prefs.set_value("access", "steering", "tilt")
	var li := LocalInput.new()
	add_child(li)
	_g = reading(20.0)
	for i in 30:
		li.sample(i)
	assert_gt(li.sample(31).steer, 0.5, "tilt steers")
	Input.action_press("steer_left")
	assert_eq(li.sample(32).steer, -1.0, "a held key wins")
	Input.action_release("steer_left")
	li.queue_free()

func test_settings_toggle_slider_and_calibrate() -> void:
	var s: Screen = load("res://src/ui/settings.tscn").instantiate()
	add_child(s)
	await get_tree().process_frame
	s.call("show_tab", "Controls")
	await get_tree().process_frame
	var mode := s.find_child("Steering", true, false) as OptionButton
	assert_true(mode != null, "Steering option")
	assert_eq(mode.selected, 0, "Stick by default")
	mode.select(1)
	mode.item_selected.emit(1)
	assert_eq(str(Prefs.get_value("access", "steering")), "tilt")
	var sens := s.find_child("TiltSensitivity", true, false) as HSlider
	assert_true(sens != null, "sensitivity slider")
	sens.value = 1.5
	assert_near(float(Prefs.get_value("access", "tilt_sensitivity")), 1.5, 0.001)
	_g = reading(14.0)
	var cal := s.find_child("TiltCalibrate", true, false) as Button
	assert_true(cal != null, "calibrate button")
	assert_true(cal.text.begins_with("Calibrate"))
	cal.pressed.emit()
	assert_near(float(Prefs.get_value("access", "tilt_neutral")), 14.0, 0.05, "current roll stored as neutral")
	var hint := s.find_child("TiltHint", true, false) as Label
	assert_true(hint != null and not hint.text.contains("\n"), "one-line hint")
	Prefs.load_prefs()
	assert_eq(str(Prefs.get_value("access", "steering")), "tilt", "saved to disk")
	assert_near(float(Prefs.get_value("access", "tilt_neutral")), 14.0, 0.05, "neutral saved")
	mode.select(0)
	mode.item_selected.emit(0)
	assert_eq(str(Prefs.get_value("access", "steering")), "stick")
	s.queue_free()

func test_touch_stick_shows_tilt_hint() -> void:
	var tc := TouchControls.new()
	tc.size = Vector2(1600, 900)
	add_child(tc)
	await get_tree().process_frame
	assert_eq(tc.stick_hint(), "", "no hint with the stick")
	Prefs.set_value("access", "steering", "tilt")
	assert_eq(tc.stick_hint(), "Tilt to steer")
	tc.queue_free()
