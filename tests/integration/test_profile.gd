extends TestCase
## 0.10.2 (owner): a full Profile page: name, age and a profile picture picked from a preset set.
## Stored on the device only (age and picture never go over the network; the name does, as before).

const TMP := "user://test_profile.cfg"
var _old_path: String

func before_each() -> void:
	_old_path = Prefs.save_path
	Prefs.save_path = TMP
	DirAccess.remove_absolute(TMP)
	Prefs.load_prefs()
	Prefs.apply_all()

func after_each() -> void:
	DirAccess.remove_absolute(TMP)
	Prefs.save_path = _old_path
	Prefs.load_prefs()
	Prefs.apply_all()

func test_profile_page_sets_name_age_and_picture_and_they_persist() -> void:
	var p: Screen = load("res://src/ui/profile.tscn").instantiate()
	add_child(p)
	await get_tree().process_frame
	var name_field := p.find_child("NameField", true, false) as LineEdit
	var age := p.find_child("AgeField", true, false) as SpinBox
	var grid := p.find_child("Avatars", true, false) as GridContainer
	assert_true(name_field != null and age != null and grid != null, "name, age and picture controls")
	assert_eq(grid.get_child_count(), AvatarArt.COUNT, "every preset picture offered")
	name_field.text = "Pavan"
	name_field.text_changed.emit("Pavan")
	age.value = 24
	(grid.get_child(5) as BaseButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(Prefs.driver_name(), "Pavan")
	assert_eq(Net.local_name, "Pavan", "the name you play under")
	assert_eq(int(Prefs.get_value("profile", "age")), 24)
	assert_eq(int(Prefs.get_value("profile", "avatar")), 5)
	p.queue_free()
	Prefs.load_prefs()  # read back from disk
	assert_eq(int(Prefs.get_value("profile", "age")), 24, "age saved on the device")
	assert_eq(int(Prefs.get_value("profile", "avatar")), 5, "picture saved on the device")

func test_age_and_picture_stay_on_the_device() -> void:
	Prefs.set_value("profile", "age", 30)
	Prefs.set_value("profile", "avatar", 3)
	var sent := Prefs.look()
	assert_false(sent.has("age") or sent.has("avatar"), "the look sent to other players carries no age or picture")

func test_preset_pictures_are_distinct() -> void:
	var seen := {}
	for i in AvatarArt.COUNT:
		var tex := AvatarArt.make(i)
		assert_eq(tex.get_width(), AvatarArt.SIZE, "picture %d size" % i)
		seen[Marshalls.raw_to_base64(tex.get_image().get_data()).md5_text()] = true
	assert_eq(seen.size(), AvatarArt.COUNT, "all different")

func test_main_menu_shows_the_profile_chip() -> void:
	Prefs.set_value("profile", "name", "Pavan")
	var m: Screen = load("res://src/ui/main_menu.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	var chip := m.find_child("ProfileChip", true, false) as Button
	assert_true(chip != null and chip.text.contains("Pavan") and chip.icon != null, "avatar + name, opens the Profile")
	chip.pressed.emit()
	assert_eq(UiKit.last_navigation, "res://src/ui/profile.tscn")
	m.queue_free()

## Hotfix 0.11.5: the Profile page had no Back button (no way out on a phone). Back + Android's back
## gesture both return to the main menu.
func test_profile_has_a_way_back() -> void:
	var p: Screen = load("res://src/ui/profile.tscn").instantiate()
	add_child(p)
	await get_tree().process_frame
	var back := p.find_child("Back", true, false) as Button
	assert_true(back != null and back.is_visible_in_tree(), "Back button")
	back.pressed.emit()
	assert_eq(UiKit.last_navigation, "res://src/ui/main_menu.tscn", "back to the menu")
	p.queue_free()

## Every menu screen except the title and the main menu has a Back button, and Android's system back
## gesture (NOTIFICATION_WM_GO_BACK_REQUEST) takes it back too.
func test_every_screen_has_back_and_android_back_works() -> void:
	for path in ["res://src/ui/profile.tscn", "res://src/ui/garage.tscn", "res://src/ui/settings.tscn",
			"res://src/ui/credits.tscn", "res://src/ui/host_join.tscn"]:
		var s: Screen = load(path).instantiate()
		add_child(s)
		await get_tree().process_frame
		assert_true(s.find_child("Back", true, false) != null, path + ": Back button")
		UiKit.last_navigation = ""
		s.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
		assert_eq(UiKit.last_navigation, "res://src/ui/main_menu.tscn", path + ": Android back returns to the menu")
		s.queue_free()
		await get_tree().process_frame
