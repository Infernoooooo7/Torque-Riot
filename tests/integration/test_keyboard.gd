extends TestCase
## 2.0.1 (owner, stuck on the owner login): the phone's keyboard must never cover the way out. On every
## screen with a text field the header stays, the field stays above the keyboard, and there is always a
## way to close it. The keyboard height is the one in the owner's screenshot (68% of the screen).

const PHONE := Vector2i(1426, 648)
const SETTLE := 24  ## frames: the page has also finished sliding in
const KEYBOARD_H := 442.0
const TYPING := {"host_join": "NameField", "profile": "NameField", "garage": "NameField"}

var vp: SubViewport

func before_each() -> void:
	vp = SubViewport.new()
	vp.size = PHONE
	add_child(vp)

func after_each() -> void:
	Screen.test_keyboard_height = -1.0
	vp.queue_free()
	Net.leave("")

func _type_in(s: Screen, field: Control) -> void:
	field.grab_focus()
	Screen.test_keyboard_height = KEYBOARD_H
	for i in SETTLE:
		await get_tree().process_frame

func _check(s: Screen, field: Control, where: String) -> void:
	var top := PHONE.y - KEYBOARD_H
	var back := s.back_button.get_global_rect()
	assert_true(s.back_button.is_visible_in_tree() and Rect2(0, 0, PHONE.x, top).encloses(back), "%s: Back at %s" % [where, back])
	var r := field.get_global_rect()
	assert_true(r.end.y <= top + 0.5, "%s: %s ends at %.0f, the keyboard starts at %.0f" % [where, field.name, r.end.y, top])
	assert_true(r.position.y >= back.end.y - 0.5, "%s: %s (%s) does not run into the header (%s)" % [where, field.name, r, back])

func test_owner_login_keeps_back_and_the_field_in_view() -> void:
	RedlineCareerHarness.fresh()
	RedlineHub.open_tab = "owner"
	var hub := (load(RedlineHub.SCENE) as PackedScene).instantiate() as RedlineHub
	vp.add_child(hub)
	await get_tree().process_frame
	for f: String in ["Key", "Login", "Password", "Again"]:
		var field := hub.find_child(f, true, false) as LineEdit
		await _type_in(hub, field)
		_check(hub, field, "owner login")
	Screen.test_keyboard_height = 0.0
	for i in 3:
		await get_tree().process_frame
	var form := hub.find_child("Form", true, false) as Control
	assert_true(form.get_global_rect().position.y >= hub.back_button.get_global_rect().end.y, "the form is back under the header")
	RedlineCareerHarness.restore()

func test_every_typing_screen_keeps_back_and_the_field_in_view() -> void:
	for id: String in TYPING:
		Screen.test_keyboard_height = 0.0
		var s: Screen = load("res://src/ui/%s.tscn" % id).instantiate()
		vp.add_child(s)
		await get_tree().process_frame
		var field := s.find_child(TYPING[id], true, false) as Control
		await _type_in(s, field)
		_check(s, field, id)
		s.queue_free()
		await get_tree().process_frame

func test_done_and_android_back_close_the_keyboard_first() -> void:
	var s: Screen = load("res://src/ui/profile.tscn").instantiate()
	vp.add_child(s)
	await get_tree().process_frame
	var field := s.find_child("NameField", true, false) as Control
	var done := s.find_child("DoneTyping", true, false) as Button
	assert_false(done.visible, "no Done button until the keyboard is open")
	await _type_in(s, field)
	assert_true(done.is_visible_in_tree(), "Done beside the title while typing")
	done.pressed.emit()
	assert_false(field.has_focus(), "Done stops typing")
	await _type_in(s, field)
	UiKit.last_navigation = ""
	s.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_eq(UiKit.last_navigation, "", "the first back swipe only closes the keyboard")
	assert_false(field.has_focus())
	Screen.test_keyboard_height = 0.0
	await get_tree().process_frame
	s.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_ne(UiKit.last_navigation, "", "the next one leaves")

func test_the_owner_key_can_be_pasted() -> void:
	assert_eq(RedlineOwnerTab.clean_key("  abcde-fghij klmno\npqrst-uvwxy "), "abcde-fghij klmno pqrst-uvwxy")
