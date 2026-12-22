extends TestCase
## M6-02 / M6-06: every screen instantiates headless without errors, has its focusable controls
## chained for gamepad navigation, animates within 150–250 ms; credits list every CREDITS.md entry.

const SCREENS := {
	"launch": "res://src/ui/launch.tscn",
	"title": "res://src/ui/title.tscn",
	"main_menu": "res://src/ui/main_menu.tscn",
	"host_join": "res://src/ui/host_join.tscn",
	"lobby": "res://src/ui/lobby.tscn",
	"garage": "res://src/ui/garage.tscn",
	"settings": "res://src/ui/settings.tscn",
	"touch_layout_editor": "res://src/ui/touch_layout_editor.tscn",
	"credits": "res://src/ui/credits.tscn",
	"pause": "res://src/ui/pause_menu.tscn",
	"results": "res://src/ui/results_screen.tscn",
	"how_to_play": "res://src/ui/how_to_play.tscn",
}

func after_each() -> void:
	get_tree().paused = false
	if Net.state != Net.State.OFFLINE:
		Net.leave("")

func _open(path: String, setup: Callable = Callable()) -> Screen:
	var s: Screen = load(path).instantiate()
	if setup.is_valid():
		setup.call(s)
	add_child(s)
	await get_tree().process_frame
	await get_tree().process_frame
	return s

func _assert_focus_chained(s: Screen, label: String) -> void:
	var list := UiKit.focusables(s)
	assert_gt(float(list.size()), 0.0, label + ": has focusable controls")
	for c: Control in list:
		for side: NodePath in [c.focus_neighbor_top, c.focus_neighbor_bottom, c.focus_neighbor_left, c.focus_neighbor_right]:
			assert_true(c.get_node_or_null(side) is Control and (c.get_node(side) as Control).is_visible_in_tree(),
				"%s: %s neighbour %s resolves to a visible control" % [label, c.name, side])

func test_every_screen_loads_with_focus_chain() -> void:
	for key: String in SCREENS:
		var setup := Callable()
		if key == "results":
			setup = func(s: Screen) -> void:
				s.set("standings", [[0, "Ana", 5], [1, "Bo", 3], [2, "Cy", 1]])
				s.set("awards", {"Most Smashes": "Ana"})
				s.set("can_rematch", true)
		if key == "pause":
			setup = func(s: Screen) -> void: s.set("lan", true)
		if key == "how_to_play":
			setup = func(s: Screen) -> void: s.set("pauses", false)
		var s := await _open(SCREENS[key], setup)
		_assert_focus_chained(s, key)
		s.queue_free()
		await get_tree().process_frame

func test_transitions_within_style_guide() -> void:
	assert_true(Screen.ENTER_S >= 0.15 and Screen.ENTER_S <= 0.25, "150–250 ms")
	var s := await _open(SCREENS["credits"])
	await get_tree().create_timer(Screen.ENTER_S + 0.1).timeout
	assert_near(s.modulate.a, 1.0, 0.01, "faded in")
	s.queue_free()

func test_settings_tabs_each_chain_focus() -> void:
	var s := await _open(SCREENS["settings"])
	for t: String in s.get("TABS"):
		s.call("show_tab", t)
		await get_tree().process_frame
		_assert_focus_chained(s, "settings/" + t)
	s.queue_free()

func test_title_and_menu_navigation() -> void:
	var t := await _open(SCREENS["title"])
	(t.find_child("Start", true, false) as Button).pressed.emit()
	assert_eq(UiKit.last_navigation, "res://src/ui/main_menu.tscn")
	t.queue_free()
	var m := await _open(SCREENS["main_menu"])
	for pair: Array in [["Battle", "Start", "drive_test"], ["Race", "Start", "drive_test"], ["TimeTrial", "Start", "drive_test"],
			["DailyChallenge", "Start", "drive_test"], ["Multiplayer", "JoinGame", "host_join"], ["", "Garage", "garage"],
			["", "Settings", "settings"], ["", "ProfileChip", "profile"], ["", "Back", "launch"]]:  # 2.0.1: a tile, then its button
		UiKit.last_navigation = ""
		if not str(pair[0]).is_empty():
			(m.find_child(pair[0], true, false) as Button).pressed.emit()
			assert_eq(UiKit.last_navigation, "", "a tile only shows its options")
		(m.find_child(pair[1], true, false) as Button).pressed.emit()
		assert_true(UiKit.last_navigation.contains(pair[2]), "%s %s" % [pair[0], pair[1]])
	DailyChallenge.pending = {}
	m.queue_free()
	var st := await _open(SCREENS["settings"])
	st.call("show_tab", "About")
	(st.find_child("Credits", true, false) as Button).pressed.emit()
	assert_true(UiKit.last_navigation.contains("credits"), "Credits live in Settings > About")
	st.queue_free()

func test_back_goes_to_menu() -> void:
	var s := await _open(SCREENS["garage"])
	s.back_button.pressed.emit()
	assert_eq(UiKit.last_navigation, Screen.MENU)
	s.queue_free()

func test_results_buttons_and_podium() -> void:
	var fired := [false]
	var s := await _open(SCREENS["results"], func(r: Screen) -> void:
		r.set("standings", [[0, "Ana", 5], [1, "Bo", 3]])
		r.set("can_rematch", false))
	assert_true(s.find_child("Podium", true, false) != null)
	assert_false((s.find_child("Rematch", true, false) as Button).visible, "only the host can rematch")
	s.connect("menu_requested", func() -> void: fired[0] = true)
	(s.find_child("Menu", true, false) as Button).pressed.emit()
	assert_true(fired[0])
	s.queue_free()

func test_pause_practice_pauses_and_resumes() -> void:
	var s := await _open(SCREENS["pause"])
	assert_true(get_tree().paused, "practice pause stops the match")
	(s.find_child("Resume", true, false) as Button).pressed.emit()
	assert_false(get_tree().paused, "resumed")

func test_credits_list_every_entry() -> void:
	var expected: PackedStringArray = []
	for raw in FileAccess.get_file_as_string("res://CREDITS.md").split("\n"):
		if raw.strip_edges().begins_with("- "):
			expected.append(raw.strip_edges().substr(2).replace("**", ""))
	assert_gt(float(expected.size()), 8.0, "CREDITS.md has entries")
	var s := await _open(SCREENS["credits"])
	var shown: PackedStringArray = []
	for l in s.find_children("*", "Label", true, false):
		shown.append((l as Label).text)
	for e in expected:
		assert_true(shown.has(e), "credits show: " + e)
	s.queue_free()
