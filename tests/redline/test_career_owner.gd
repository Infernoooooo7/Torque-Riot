extends TestCase
## The owner's page, used the way the owner uses it: fields and buttons only. Keys and passwords are
## random, made for each test.

var hub: RedlineHub
var key: String
var pw: String

func before_each() -> void:
	RedlineCareerHarness.fresh()
	key = RedlineCareerHarness.make_key()
	pw = RedlineCareerHarness.make_password()
	RedlineHub.open_tab = "owner"
	hub = (load(RedlineHub.SCENE) as PackedScene).instantiate()
	add_child(hub)
	await get_tree().process_frame

func after_each() -> void:
	hub.queue_free()
	RedlineCareerHarness.restore()

func _type(values: Dictionary) -> void:
	for id: String in values:
		(hub.find_child(id, true, false) as LineEdit).text = values[id]

func _press(id: String) -> void:
	assert_true(RedlineCareerHarness.press(hub, id), "press " + id)
	var start := Time.get_ticks_msec()
	await get_tree().process_frame
	while RedlineAdmin.busy and Time.get_ticks_msec() - start < 5000:  # checked on a worker thread
		await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

func _message() -> String:
	var l := hub.find_child("Message", true, false) as Label
	return l.text if l != null else ""

func _set_up() -> void:
	_type({"Key": key.to_lower(), "Login": "Owner", "Password": pw, "Again": pw})
	await _press("Submit")

func test_first_use_asks_for_the_key_and_a_login() -> void:
	for id: String in ["Key", "Password", "Again"]:
		var f := hub.find_child(id, true, false) as LineEdit
		assert_true(f.secret, id + " is hidden")
		assert_eq(f.virtual_keyboard_type, LineEdit.KEYBOARD_TYPE_PASSWORD, id + ": password keyboard")
	(hub.find_child("Show", true, false) as Button).button_pressed = true
	assert_false((hub.find_child("Key", true, false) as LineEdit).secret, "can be shown while typing")
	assert_false(hub.owner_tag.visible)
	_type({"Key": "AAAAA-BBBBB", "Login": "Owner", "Password": pw, "Again": pw})
	await _press("Submit")
	assert_eq(_message(), RedlineAdmin.WRONG_KEY)
	assert_eq((hub.find_child("Password", true, false) as LineEdit).text, "", "passwords are cleared after a try")
	await _set_up()
	assert_true(RedlineAdmin.signed_in(), _message())
	assert_true(hub.owner_tag.visible, "OWNER tag")
	assert_true(hub.find_child("Tools", true, false) != null, "the tools open")
	assert_true(hub.find_child("Key", true, false) == null, "and the form is gone")

func test_sign_out_and_back_in() -> void:
	await _set_up()
	await _press("SignOut")
	assert_false(hub.owner_tag.visible)
	assert_true(hub.find_child("Key", true, false) == null, "a normal sign in does not ask for the key")
	_type({"Login": "Owner", "Password": pw + "x"})
	await _press("Submit")
	assert_eq(_message(), RedlineAdmin.WRONG_LOGIN)
	_type({"Login": "Owner", "Password": pw})
	await _press("Submit")
	assert_true(RedlineAdmin.signed_in())

func test_five_wrong_passwords_lock_the_button() -> void:
	await _set_up()
	await _press("SignOut")
	for i in 5:
		_type({"Login": "Owner", "Password": "wrong%d" % i})
		await _press("Submit")
	assert_true(_message().begins_with("Too many wrong tries"), _message())
	await get_tree().process_frame
	assert_true(RedlineCareerHarness.button(hub, "Submit").disabled, "no more tries for now")
	var later := Time.get_unix_time_from_system() + RedlineAdmin.WAIT_S + 1.0
	RedlineAdmin.now = func() -> float: return later
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(RedlineCareerHarness.button(hub, "Submit").disabled, "after the wait it opens again")

func test_forgot_password_sets_up_again_with_the_key() -> void:
	await _set_up()
	await _press("SignOut")
	await _press("Forgot")
	pw = RedlineCareerHarness.make_password()
	await _set_up()
	assert_true(RedlineAdmin.signed_in())
	RedlineAdmin.sign_out()
	assert_eq(await RedlineAdmin.sign_in("Owner", pw), "", "the new password counts")

func test_change_password() -> void:
	await _set_up()
	await _press("ChangePassword")
	var fresh := RedlineCareerHarness.make_password()
	_type({"Login": "Owner", "Old": pw, "Password": fresh, "Again": fresh})
	await _press("Submit")
	assert_true(hub.find_child("Tools", true, false) != null, "back to the tools: " + _message())
	RedlineAdmin.sign_out()
	assert_eq(await RedlineAdmin.sign_in("Owner", fresh), "")

func test_every_car_and_upgrade_is_free_and_the_career_comes_back() -> void:
	RedlineCareerHarness.give(700)
	RedlineProfile.select("brisk_rs")
	await _set_up()
	hub.show_tab("garage")
	await _press("Car_nocturne_x")
	await _press("Action")
	assert_eq(RedlineProfile.selected, "nocturne_x", "driven without buying")
	hub.show_tab("upgrades")
	await _press("Buy")
	assert_eq(int(RedlineProfile.levels("nocturne_x")["engine"]), 1)
	hub.show_tab("owner")
	(hub.find_child("Level_tyres", true, false) as HSlider).value = 4
	assert_eq(int(RedlineProfile.levels("nocturne_x")["tyres"]), 4, "a slider sets any level")
	await _press("MaxAll")
	assert_eq(RedlineProfile.levels("nocturne_x"), RedlineUpgrades.maxed())
	assert_eq(int((hub.find_child("Level_aero", true, false) as HSlider).value), 5, "the sliders follow")
	await _press("ResetLevels")
	assert_eq(RedlineProfile.levels("nocturne_x"), RedlineUpgrades.sanitize({}))
	(hub.find_child("CreditsBox", true, false) as SpinBox).value = 250000
	assert_eq(RedlineProfile.credits, 250000)
	hub.show_tab("career")
	await _press("NextChapter")
	await _press("NextChapter")
	assert_false(RedlineCareerHarness.button(hub, "Race").disabled and hub.find_child("Race", true, false).text != "Choose another car", "every event is open")
	hub.show_tab("owner")
	await _press("SignOut")
	assert_eq(RedlineProfile.credits, 700)
	assert_eq(RedlineProfile.selected, "brisk_rs")
	assert_eq(hub.showroom.car_id, "brisk_rs", "the earned car is back on the floor")
	assert_eq(RedlineProfile.owned.size(), 1)

func test_playing_as_a_normal_player() -> void:
	await _set_up()
	var t := hub.find_child("Unlocked", true, false) as Button
	t.button_pressed = false
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(RedlineProfile.unlocked())
	assert_false((hub.find_child("Level_tyres", true, false) as HSlider).editable, "no free levels then")
	(hub.find_child("CreditsBox", true, false) as SpinBox).value = 9000
	hub.show_tab("garage")
	await _press("Car_tanuki_s")
	await _press("Action")
	assert_eq(RedlineProfile.credits, 0, "bought with test credits")
	RedlineAdmin.sign_out()
	assert_false(RedlineProfile.owns("tanuki_s"), "not in the career")

func test_reset_career_asks_twice() -> void:
	RedlineCareerHarness.give(5555)
	RedlineProfile.select("brisk_rs")
	await _set_up()
	await _press("ResetCareer")
	assert_eq(int(RedlineProfile.earned().data["credits"]), 5555, "the first press only asks")
	await _press("ResetCareer")
	assert_eq(int(RedlineProfile.earned().data["credits"]), RedlineRewards.ECONOMY.start_credits)

func test_the_form_rises_above_the_phone_keyboard() -> void:
	# 2.0.1: the form shrinks and scrolls instead of sliding over Back (tests/integration/test_keyboard.gd
	# measures it at the phone's size); here: every field is reachable with the keyboard open.
	var room := hub.get_viewport_rect().size.y * 0.35
	Screen.test_keyboard_height = hub.get_viewport_rect().size.y - room
	for id: String in ["Again", "Key", "Password", "Login"]:
		var f := hub.find_child(id, true, false) as LineEdit
		f.grab_focus()
		for i in 5:
			await get_tree().process_frame
		var r := f.get_global_rect()
		assert_true(r.end.y <= room and r.position.y >= hub.back_button.get_global_rect().end.y, "%s at %s, room %.0f" % [id, r, room])
	Screen.test_keyboard_height = -1.0

func test_nothing_typed_is_left_behind() -> void:
	_type({"Key": key, "Login": "Owner", "Password": pw, "Again": pw})
	var fields: Array = hub.find_children("*", "LineEdit", true, false)
	hub.show_tab("career")
	assert_true(RedlineCareerHarness.texts(hub).find(pw) == -1)
	for f: LineEdit in fields.filter(func(x: Object) -> bool: return is_instance_valid(x)):
		assert_true(f.name == "Login" or f.text.is_empty(), "%s was cleared" % f.name)
