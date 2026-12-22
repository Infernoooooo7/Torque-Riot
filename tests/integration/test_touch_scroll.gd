extends TestCase
## 2.0.2: on a phone every list scrolls by dragging anywhere on it, also on its buttons and cards
## (owner: "scrollable car selection ... it's kinda stuck and i can't swap to last car").

const SIZE := Vector2i(1426, 648)
const STEPS := 12

var _vp: SubViewport

func before_each() -> void:
	RedlineCareerHarness.fresh()
	Input.emulate_touch_from_mouse = true  # what a touchscreen reports; ScrollContainer asks for it
	_vp = SubViewport.new()
	_vp.size = SIZE
	add_child(_vp)

func after_each() -> void:
	Input.emulate_touch_from_mouse = false
	_vp.queue_free()
	RedlineCareerHarness.restore()

func _button(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed = down
	e.position = pos
	e.global_position = pos
	_vp.push_input(e, true)

## A thumb going from `a` to `b` and lifting.
func _swipe(a: Vector2, b: Vector2) -> void:
	_button(a, true)
	var at := a
	for i in STEPS:
		var to := a.lerp(b, (i + 1.0) / STEPS)
		var e := InputEventMouseMotion.new()
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		e.position = to
		e.global_position = to
		e.relative = to - at
		_vp.push_input(e, true)
		at = to
		await get_tree().process_frame
	_button(b, false)
	await get_tree().process_frame

func _hub() -> RedlineHub:
	RedlineHub.open_tab = "garage"
	var hub: RedlineHub = (load(RedlineHub.SCENE) as PackedScene).instantiate()
	_vp.add_child(hub)
	for i in 30:
		await get_tree().process_frame
	return hub

func test_the_car_strip_is_dragged_by_its_cards() -> void:
	var hub := await _hub()
	var strip := hub.find_child("Cars", true, false) as ScrollContainer
	var last := hub.find_child("Car_" + str(RedlineCars.cars()[-1].id), true, false) as Button
	var tab := hub.find_child("CarName", true, false) as Label
	var before := tab.text
	var r := strip.get_global_rect()
	assert_false(r.encloses(last.get_global_rect()), "the last car starts out of sight")
	for k in RedlineCars.cars().size():
		if r.grow(2.0).encloses(last.get_global_rect()):
			break
		await _swipe(Vector2(r.end.x - 60.0, r.get_center().y), Vector2(r.position.x + 60.0, r.get_center().y))
		for i in 40:  # it glides on after the thumb lifts
			await get_tree().process_frame
	assert_true(r.grow(2.0).encloses(last.get_global_rect()), "swiped to the last car: %s in %s" % [last.get_global_rect(), r])
	assert_eq(tab.text, before, "swiping picks nothing")
	var c := last.get_global_rect().get_center()
	_button(c, true)
	await get_tree().process_frame
	_button(c, false)
	await get_tree().process_frame
	assert_eq(tab.text, RedlineCars.cars()[-1].display_name, "a tap does")

func test_arrows_reach_every_car() -> void:
	var hub := await _hub()
	var next := hub.find_child("NextCar", true, false) as Button
	var name_label := hub.find_child("CarName", true, false) as Label
	var strip := hub.find_child("Cars", true, false) as ScrollContainer
	for i in RedlineCars.cars().size():
		if not next.disabled:
			next.pressed.emit()
	for i in 3:
		await get_tree().process_frame
	var last := hub.find_child("Car_" + str(RedlineCars.cars()[-1].id), true, false) as Button
	assert_eq(name_label.text, RedlineCars.cars()[-1].display_name)
	assert_true(next.disabled, "the end of the row")
	assert_true(strip.get_global_rect().grow(2.0).encloses(last.get_global_rect()), "and it is in view")

func test_pages_of_cards_scroll_too() -> void:
	var s: Screen = load("res://src/ui/settings.tscn").instantiate()
	_vp.add_child(s)
	(s.find_child("Tab_controls", true, false) as Button).pressed.emit() if s.find_child("Tab_controls", true, false) != null else null
	for i in 30:
		await get_tree().process_frame
	for sc: ScrollContainer in s.find_children("*", "ScrollContainer", true, false):
		for c: Control in sc.find_children("*", "Control", true, false):
			if c.get_viewport() != _vp or c is Range or c is LineEdit or c is TextEdit or c is ScrollContainer or c.get_parent() is Range:
				continue
			assert_ne(c.mouse_filter, Control.MOUSE_FILTER_STOP, "%s lets a drag through to the page" % s.get_path_to(c))
