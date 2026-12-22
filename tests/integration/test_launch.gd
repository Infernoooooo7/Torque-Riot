extends TestCase
## 2.0.1 (owner): the very first screen asks RIOT or REDLINE.

var s: Screen

func before_each() -> void:
	s = (load("res://src/ui/launch.tscn") as PackedScene).instantiate()

func after_each() -> void:
	s.queue_free()
	Prefs.set_value("profile", "last_game", "riot", false)

func _open() -> void:
	add_child(s)
	await get_tree().process_frame
	await get_tree().process_frame

func test_it_is_the_first_scene() -> void:
	assert_eq((load("res://src/main/main.gd") as GDScript).get_script_constant_map()["MENU_SCENE"], Screen.LAUNCH)

func test_each_half_opens_its_game() -> void:
	await _open()
	for half: Array in [["Riot", "main_menu", "riot"], ["Redline", "hub", "redline"]]:
		(s.find_child(half[0], true, false) as Button).pressed.emit()
		assert_true(UiKit.last_navigation.contains(half[1]), half[0])
		assert_eq(str(Prefs.get_value("profile", "last_game")), half[2])

func test_the_halves_share_the_screen_without_overlap() -> void:
	await _open()
	var a := s.find_child("Riot", true, false) as Button
	var b := s.find_child("Redline", true, false) as Button
	var w := s.size.x
	var h := s.size.y
	for p: Vector2 in [Vector2(w * 0.2, h * 0.5), Vector2(w * 0.53, h * 0.1), Vector2(w * 0.42, h * 0.9)]:
		assert_true(a._has_point(p) and not b._has_point(p), "RIOT at %s" % p)
	for p: Vector2 in [Vector2(w * 0.8, h * 0.5), Vector2(w * 0.6, h * 0.1), Vector2(w * 0.47, h * 0.95)]:
		assert_true(b._has_point(p) and not a._has_point(p), "REDLINE at %s" % p)

func test_the_last_game_is_picked_first() -> void:
	Prefs.set_value("profile", "last_game", "redline", false)
	await _open()
	assert_true((s.find_child("Redline", true, false) as Button).has_focus())
	assert_true(s.back_button == null, "nothing before this screen")
