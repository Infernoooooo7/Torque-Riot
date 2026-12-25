extends TestCase
## 2.17.1 (owner: "Riot still crashes the game, as soon as i click on it", on 2.17.0, where that page was already a
## still picture): on a phone that closed on RIOT's home, RIOT opens as another page, made only of what the
## Settings page is made of, which works there. And the reason for a crash waits on the next start.

const TMP := "user://test_riot_simple.cfg"

var _cares: Dictionary
var _place: String

func before_each() -> void:
	_cares = BlackBox.cares.duplicate(true)
	DirAccess.remove_absolute(TMP)

func after_each() -> void:
	BlackBox.cares = _cares
	BlackBox.trying = ""
	DirAccess.remove_absolute(TMP)

func _careful() -> void:
	BlackBox.cares = {"main_menu": [BlackBox.PLAIN, BlackBox.RECIPES["main_menu"]]}

func _open(scene: String) -> Screen:
	var s := (load(scene) as PackedScene).instantiate() as Screen
	add_child(s)
	await physics_frames(3)
	return s

func test_riot_leads_to_the_simple_page_only_where_it_closed() -> void:
	BlackBox.cares = {}
	assert_eq(BlackBox.stand_in(Screen.MENU), Screen.MENU)
	_careful()
	assert_eq(BlackBox.stand_in(Screen.MENU), BlackBox.STAND_INS["main_menu"])
	assert_eq(BlackBox.stand_in(RedlineHub.SCENE), RedlineHub.SCENE, "REDLINE as ever")
	assert_true(ResourceLoader.exists(BlackBox.STAND_INS["main_menu"]))

func test_the_phone_it_is_known_to_close_on_never_opens_it_first() -> void:
	assert_true(BlackBox.closes_on("main_menu", "Adreno (TM) 829"), "even with its notes lost")
	assert_false(BlackBox.closes_on("main_menu", "Adreno (TM) 740"))
	assert_false(BlackBox.closes_on("hub", "Adreno (TM) 829"))

func test_every_mode_starts_from_the_simple_page() -> void:
	_careful()
	var s := await _open(BlackBox.STAND_INS["main_menu"])
	for id: String in ["battle", "race", "trial"]:
		s.call("show_mode", id)
		await physics_frames(2)
		UiKit.last_navigation = ""
		(s.find_child("Start", true, false) as Button).pressed.emit()
		assert_true(UiKit.last_navigation.contains("drive_test"), id)
		assert_eq(str(Prefs.get_value("profile", "practice_mode")), {"battle": "scrap_brawl", "race": "race", "trial": "time_trial"}[id])
	s.call("show_mode", "daily")
	await physics_frames(2)
	(s.find_child("Start", true, false) as Button).pressed.emit()
	assert_false(DailyChallenge.pending.is_empty())
	DailyChallenge.pending = {}
	s.call("show_mode", "wifi")
	await physics_frames(2)
	assert_true(s.find_child("JoinGame", true, false) is Button and s.find_child("HostGame", true, false) is Button)
	s.free()

func test_the_simple_page_has_nothing_settings_has_not() -> void:
	_careful()
	var s := await _open(BlackBox.STAND_INS["main_menu"])
	for id: String in ["battle", "race", "trial", "daily", "wifi"]:
		s.call("show_mode", id)
		await physics_frames(2)
		for n: Node in s.find_children("*", "", true, false):
			assert_false(n is SubViewport or n is Picker or n is PictureTile or n is Node3D, "%s: %s" % [id, n.get_path()])
	s.free()
	var todo: Array[String] = [BlackBox.STAND_INS["main_menu"]]
	var seen := {}
	while not todo.is_empty():
		var path: String = todo.pop_back()
		if seen.has(path):
			continue
		seen[path] = true
		for d in ResourceLoader.get_dependencies(path):
			todo.append(d.get_slice("::", d.get_slice_count("::") - 1))
	for path: String in seen:
		assert_false(path.contains("menu_backdrop") or path.contains("main_menu.gd"), path)

func test_the_usual_page_can_be_tried_and_is_back_once_it_held() -> void:
	_careful()
	BlackBox.trying = "main_menu"
	assert_eq(BlackBox.stand_in(Screen.MENU), Screen.MENU)
	assert_eq(BlackBox.care("main_menu"), BlackBox.FULL, "tried as it is")
	var was := BlackBox.place()
	BlackBox.at("main_menu, first pictures")
	assert_eq(BlackBox.trying, "main_menu", "not through yet")
	BlackBox.held("main_menu")
	assert_eq(BlackBox.trying, "")
	assert_eq(BlackBox.stand_in(Screen.MENU), Screen.MENU, "from now on")
	assert_false(BlackBox.closes_on("main_menu", "Adreno (TM) 829"), "on that phone too")
	BlackBox.at(was)

func test_androids_words_are_kept() -> void:
	var a: Node = (load("res://src/autoload/black_box.gd") as GDScript).new()
	a.save_path = TMP
	a.open()
	a.at("main_menu")
	a.free()
	var b: Node = (load("res://src/autoload/black_box.gd") as GDScript).new()
	b.save_path = TMP
	b.open()
	assert_true(b.just_died, "the last run ended by itself")
	b.keep(PackedStringArray(["crash in the phone's native code, on GLThread"]))
	b.close()
	b.free()
	for start in 2:
		var c: Node = (load("res://src/autoload/black_box.gd") as GDScript).new()
		c.save_path = TMP
		c.open()
		assert_false(c.just_died)
		assert_eq(Array(c.deaths), ["crash in the phone's native code, on GLThread"], "still there after start %d" % start)
		c.close()
		c.free()

func test_the_reason_waits_on_the_next_start() -> void:
	var stop: String = BlackBox.last_stop
	BlackBox.last_stop = "2.17.0 in main_menu, first pictures"
	var s := await _open("res://src/ui/crash_card.tscn")
	var said := (s.find_child("Where", true, false) as Label).text
	assert_true(said.contains("main_menu, first pictures"), said)
	(s.find_child("CopyReport", true, false) as Button).pressed.emit()
	assert_true(PhoneReport.last_copied.contains("Stopped by itself: 2.17.0 in main_menu"), PhoneReport.last_copied)
	s.free()
	BlackBox.last_stop = stop

func test_a_careful_phone_never_reads_its_own_fonts() -> void:
	for path: String in BlackBox.FONTS:
		var f := (load(path) as FontFile).duplicate() as FontFile
		assert_true(f.allow_system_fallback)
		BlackBox.own_letters(f)
		assert_false(f.allow_system_fallback, path)
