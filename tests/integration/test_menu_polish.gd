extends TestCase
## 0.10.3 (owner): a better main menu (animated 3D backdrop), menu music, click sounds and smooth,
## silky screen transitions.

func test_menus_want_music_and_a_match_stops_it() -> void:
	var m: Screen = load("res://src/ui/main_menu.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	assert_true(Audio.menu_music_on, "menus play the menu music")
	m.queue_free()
	var s := CombatHarness.session(self)
	assert_false(Audio.menu_music_on, "a match stops it")
	s.queue_free()

func test_transition_fades_through_dark() -> void:
	Transition.fade(1.0)
	await get_tree().create_timer(Transition.OUT_TIME + 0.1).timeout
	assert_near(Transition.cover_alpha(), 1.0, 0.01, "covered")
	Transition.fade(0.0)
	await get_tree().create_timer(Transition.IN_TIME + 0.1).timeout
	assert_near(Transition.cover_alpha(), 0.0, 0.01, "revealed")

func test_menu_content_glides_in_over_the_3d_scene() -> void:
	var m: Screen = load("res://src/ui/main_menu.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	var col := m.find_child("Column", true, false) as Control
	assert_lt(col.modulate.a, 0.9, "content starts faded")
	await get_tree().create_timer(Screen.ENTER_TIME + 0.15).timeout
	assert_near(col.modulate.a, 1.0, 0.01, "and glides in")
	m.queue_free()

func test_main_menu_has_an_animated_3d_backdrop_with_your_car() -> void:
	Prefs.set_value("profile", "car", 2, false)
	var m: Screen = load("res://src/ui/main_menu.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	var bd := m.find_child("MenuBackdrop", true, false) as MenuBackdrop
	assert_true(bd != null, "3D backdrop behind the menu")
	assert_eq(bd.car.car_index, 2, "showing the car you picked")
	var y0 := bd.turntable.rotation.y
	await get_tree().create_timer(0.3).timeout
	assert_ne(bd.turntable.rotation.y, y0, "on a turning turntable")
	m.queue_free()

func test_menu_buttons_click() -> void:
	var m: Screen = load("res://src/ui/main_menu.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	Audio.last_sfx = ""
	(m.find_child("Garage", true, false) as Button).pressed.emit()
	assert_true(Audio.last_sfx.begins_with("ui_"), "a click sound (%s)" % Audio.last_sfx)
	m.queue_free()
