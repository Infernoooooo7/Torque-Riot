extends TestCase
## The REDLINE hub, driven through its buttons: every page fits a phone, buying, driving, upgrading,
## painting, starting a career event and a Quick Race, and the way in from the main menu.

const SIZES: Array[Vector2i] = [Vector2i(1152, 648), Vector2i(1426, 648)]  ## 16:9 and the owner's phone, in UI units
const MIN_TOUCH := 48.0

var hub: RedlineHub

func before_each() -> void:
	RedlineCareerHarness.fresh()
	RedlineHub.open_tab = "career"
	RedlineQuickTab.choice = {}
	RedlineUpgradeTab.path = "engine"

func after_each() -> void:
	if is_instance_valid(hub):
		hub.queue_free()
	RedlineCareerHarness.restore()
	Prefs.set_value("profile", "practice_mode", "scrap_brawl")

func _open(tab: String = "career") -> void:
	RedlineHub.open_tab = tab
	hub = (load(RedlineHub.SCENE) as PackedScene).instantiate()
	add_child(hub)
	await get_tree().process_frame
	await get_tree().process_frame

func _press(id: String) -> void:
	assert_true(RedlineCareerHarness.press(hub, id), "press " + id)
	await get_tree().process_frame

func _texts() -> String:
	return RedlineCareerHarness.texts(hub)

func test_the_launch_screen_opens_the_hub_and_riots_home_fits() -> void:
	var l: Screen = load("res://src/ui/launch.tscn").instantiate()
	add_child(l)
	await get_tree().process_frame
	(l.find_child("Redline", true, false) as Button).pressed.emit()
	assert_eq(UiKit.last_navigation, RedlineHub.SCENE)
	l.queue_free()
	for size: Vector2i in SIZES:  # 2.0.1: each tile's own options, nothing stacked or cut off
		var vp := SubViewport.new()
		vp.size = size
		add_child(vp)
		var m: Screen = load("res://src/ui/main_menu.tscn").instantiate()
		vp.add_child(m)
		for tile: Array in [["Battle", ["PracticeMap", "PracticeBots", "Start"]], ["Race", ["PracticeCup", "PracticeWeather", "PracticeBots", "Start"]],
				["TimeTrial", ["PracticeMap", "PracticeTrack", "Start"]], ["DailyChallenge", ["Start"]], ["Multiplayer", ["HostGame", "JoinGame"]]]:
			(m.find_child(tile[0], true, false) as Button).pressed.emit()
			await get_tree().process_frame
			await get_tree().process_frame
			var options := m.find_child("Options", true, false) as Control
			assert_true((m.get("stage") as Control).get_global_rect().grow(1.5).encloses(options.get_global_rect()), "%s %s: options %s" % [tile[0], size, options.get_global_rect()])
			for id: String in tile[1] + ["Garage", "Settings", "ProfileChip", "Back"]:
				var c := m.find_child(id, true, false) as Control
				assert_true(c != null and c.is_visible_in_tree(), "%s has %s" % [tile[0], id])
				assert_true(Rect2(Vector2.ZERO, size).encloses(c.get_global_rect()), "%s %s on the screen" % [id, size])
			for c: Control in UiKit.focusables(m):
				assert_true(c.size.y >= MIN_TOUCH - 0.5 and c.size.x >= MIN_TOUCH - 0.5, "%s %s is thumb-sized" % [c.name, c.size])
		vp.queue_free()
		await get_tree().process_frame

func test_every_page_fits_with_thumb_sized_controls() -> void:
	RedlineCareerHarness.give(1000)
	var pw := RedlineCareerHarness.make_password()
	for size: Vector2i in SIZES:
		for signed: bool in [false, true]:
			var vp := SubViewport.new()
			vp.size = size
			add_child(vp)
			if signed:
				await RedlineAdmin.set_up(RedlineCareerHarness.make_key(), "Owner", pw, pw)
			hub = (load(RedlineHub.SCENE) as PackedScene).instantiate()
			vp.add_child(hub)
			for t: Array in RedlineHub.TABS:
				hub.show_tab(t[0])
				await get_tree().process_frame
				await get_tree().process_frame
				_check_page("%s %s" % [t[0], size])
			vp.queue_free()
			await get_tree().process_frame
			RedlineAdmin.sign_out()

func _check_page(where: String) -> void:
	var stage := hub.stage.get_global_rect().grow(1.5)
	for p: Control in hub.tab.get_children():
		assert_true(stage.encloses(p.get_global_rect()), "%s: %s %s inside %s" % [where, p.name, p.get_global_rect(), stage])
		for q: Control in hub.tab.get_children():
			assert_true(p == q or not p.get_global_rect().intersects(q.get_global_rect()), "%s: %s and %s overlap" % [where, p.name, q.name])
	for c: Control in UiKit.focusables(hub):
		if c is ScrollContainer or c.get_parent() is SpinBox:
			continue
		assert_true(c.size.y >= MIN_TOUCH - 0.5 or c is HSlider, "%s: %s is %.0f high" % [where, c.name, c.size.y])
	for l: Label in hub.find_children("*", "Label", true, false):
		assert_true(l.get_theme_font_size("font_size") >= 18, "%s: '%s' is readable" % [where, l.text])

## Where everything on the page stands, in tree order. What scrolls is left to its own scroll position.
func _layout() -> Array:
	var out: Array = []
	for c: Control in hub.tab.find_children("*", "Control", true, false):
		var n: Node = c.get_parent()
		while n != hub.tab and not n is ScrollContainer:
			n = n.get_parent()
		if n == hub.tab and c.is_visible_in_tree():
			out.append([c.name, c.get_global_rect()])
	return out

func _frames(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame

## Owner's report, 2.0.2: pick a car in the garage, go back, and the home page was squashed into a corner.
func test_a_page_looks_the_same_however_you_reach_it() -> void:
	RedlineCareerHarness.give(300000)
	RedlineProfile.buy("tanuki_s")
	RedlineProfile.select("brisk_rs")
	for size: Vector2i in SIZES:
		for t: Array in RedlineHub.TABS:
			var id: String = t[0]
			var vp := SubViewport.new()
			vp.size = size
			add_child(vp)
			RedlineHub.open_tab = id
			hub = (load(RedlineHub.SCENE) as PackedScene).instantiate()
			vp.add_child(hub)
			await _frames(55)
			var fresh := _layout()
			hub.show_tab("garage" if id != "garage" else "home")
			await _frames(55)
			hub.show_tab(id)
			await _frames(55)
			var again := _layout()
			assert_true(not fresh.is_empty() and fresh.size() == again.size(), "%s: %d and %d things on the page" % [id, fresh.size(), again.size()])
			for i in mini(fresh.size(), again.size()):
				var a: Rect2 = fresh[i][1]
				var b: Rect2 = again[i][1]
				assert_true(a.position.distance_to(b.position) < 2.0 and a.size.distance_to(b.size) < 2.0, "%s %s: %s first %s, on return %s" % [id, size, fresh[i][0], a, b])
			vp.queue_free()
			await get_tree().process_frame

func test_pick_a_car_then_back_keeps_the_home_page_whole() -> void:
	RedlineCareerHarness.give(300000)
	RedlineProfile.buy("tanuki_s")
	RedlineProfile.select("brisk_rs")
	var vp := SubViewport.new()
	vp.size = SIZES[1]
	add_child(vp)
	RedlineHub.open_tab = "home"
	hub = (load(RedlineHub.SCENE) as PackedScene).instantiate()
	vp.add_child(hub)
	await _frames()
	await _press("Go_Garage")
	await _frames()
	await _press("Car_tanuki_s")
	await _press("Action")
	assert_eq(RedlineProfile.selected, "tanuki_s")
	await _press("Back")
	await _frames()
	assert_eq(hub.tab_id, "home")
	_check_page("home after the garage")
	var stage := hub.stage.get_global_rect()
	var tiles := hub.tab.get_node("Places") as Control
	assert_near(tiles.size.x, stage.size.x, 1.5)
	for tile: Control in tiles.get_children():
		assert_true(tile.size.x > stage.size.x / (tiles.get_child_count() + 1.0), "%s is %.0f wide" % [tile.name, tile.size.x])
	assert_near((hub.tab.get_node("MyCarName") as Control).get_global_rect().end.x, stage.end.x, 1.5)
	vp.queue_free()

func test_buy_then_drive() -> void:
	RedlineCareerHarness.give(10000)
	await _open("garage")
	await _press("Car_falcata_v10")
	assert_true(RedlineCareerHarness.button(hub, "Action").disabled, "too expensive")
	assert_true(_texts().contains("115,000 more credits"), _texts())
	assert_eq(hub.showroom.car_id, "falcata_v10", "shown on the floor")
	assert_eq(RedlineProfile.selected, "brisk_rs", "but not driven")
	await _press("Car_tanuki_s")
	await _press("Action")
	assert_true(RedlineProfile.owns("tanuki_s"))
	assert_eq(RedlineProfile.selected, "tanuki_s")
	await _press("Car_brisk_rs")
	await _press("Action")
	assert_eq(RedlineProfile.selected, "brisk_rs", "back to the first car")
	assert_true(RedlineCareerHarness.button(hub, "Action").disabled, "already driving it")

func test_upgrade_previews_then_fits_the_part() -> void:
	RedlineCareerHarness.give(1500)
	await _open("upgrades")
	await _press("Part_tyres")
	var bars := hub.find_child("StatBars", true, false) as RedlineStatBars
	assert_true(_texts().contains("> "), "the change is shown beforehand")
	await get_tree().create_timer(0.5).timeout
	assert_gt(float(bars.gain["grip"]), float(bars.shown["grip"]), "a green part on the grip bar")
	var before := RedlineProfile.stats("brisk_rs").rating
	await _press("Buy")
	assert_eq(int(RedlineProfile.levels("brisk_rs")["tyres"]), 1)
	assert_eq(RedlineProfile.credits, 900)
	assert_true(_texts().contains(str(RedlineProfile.stats("brisk_rs").rating)), "the new rating at once")
	assert_gt(RedlineProfile.stats("brisk_rs").rating, before)
	await _press("Part_engine")
	await _press("Buy")
	assert_eq(RedlineProfile.credits, 0)
	assert_true(RedlineCareerHarness.button(hub, "Buy").disabled, "no money left")

func test_paint_is_shown_and_saved_per_car() -> void:
	await _open("paint")
	await _press("Swatch_4")
	assert_eq(RedlineProfile.paint("brisk_rs").to_html(false), RedlinePaintTab.COLORS[4].to_html(false))
	var page := hub.tab as RedlinePaintTab
	page.strips[0].value = 0.6
	hub.show_tab("garage")  # leaving the page saves what the strips show
	assert_near(RedlineProfile.paint("brisk_rs").h, 0.6, 0.01)
	hub.show_tab("paint")
	await _press("Factory")
	assert_eq(RedlineProfile.paint("brisk_rs").to_html(false), RedlineCars.car("brisk_rs").default_paint.to_html(false))

func test_a_strip_follows_the_thumb() -> void:
	await _open("paint")
	var s := (hub.tab as RedlinePaintTab).strips[0]
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = Vector2(s.size.x * 0.5, 20)
	s.gui_input.emit(e)
	s._gui_input(e)
	assert_near(s.value, 0.5, 0.02)

func test_career_event_starts_its_race() -> void:
	await _open("career")
	assert_true(RedlineCareerHarness.button(hub, "Event_c1_1").button_pressed, "the next event is picked")
	await _press("Event_c1_2")
	assert_true(RedlineCareerHarness.button(hub, "Race").disabled, "closed until the first is finished")
	await _press("Event_c1_1")
	await _press("Race")
	assert_eq(Redline.pending["event"], "c1_1")
	assert_eq(str(Redline.pending["player_look"]["car"]), "brisk_rs")
	assert_eq(str(Prefs.get_value("profile", "practice_mode")), Redline.MODE)
	assert_true(UiKit.last_navigation.contains("drive_test"))

func test_a_car_that_is_too_strong_is_sent_to_the_garage() -> void:
	RedlineCareerHarness.give(30000)
	RedlineProfile.buy("roadhammer_440")
	await _open("career")
	assert_true(_texts().contains("Choose another car"))
	await _press("Race")
	assert_eq(hub.tab_id, "garage")
	assert_true(Redline.pending.is_empty(), "no race started")

func test_chapters_can_be_leafed_through() -> void:
	await _open("career")
	await _press("NextChapter")
	assert_true(_texts().contains(RedlineCareer.DEF.chapter_names[1]))
	assert_true(_texts().contains("stars"), "says what opens it")
	await _press("PrevChapter")
	await _press("PrevChapter")
	assert_true(_texts().contains(RedlineCareer.DEF.chapter_names[4]), "and round the end")

func test_quick_race_uses_the_choices() -> void:
	await _open("quick")
	for id: String in ["Laps", "Rivals", "Difficulty", "Weather"]:
		(hub.find_child(id, true, false).get_node("Next") as Button).pressed.emit()
	await _press("Race")
	var p := Redline.pending
	assert_eq([p["race_laps"], p["bots"], p["bot_difficulty"], p["weather"], p["event"]], [3, 6, "hard", "storm", ""])
	assert_eq((p["redline_field"] as Array).size(), 6)

func test_back_shoulders_and_drag() -> void:
	await _open("career")
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_RIGHT_SHOULDER
	e.pressed = true
	hub._unhandled_input(e)
	assert_eq(hub.tab_id, "quick", "R1: next page")
	var yaw := hub.showroom.yaw
	var m := InputEventMouseMotion.new()
	m.button_mask = MOUSE_BUTTON_MASK_LEFT
	m.relative = Vector2(80, 0)
	hub._gui_input(m)
	assert_ne(hub.showroom.yaw, yaw, "dragging turns the car")
	UiKit.last_navigation = ""
	hub.back_button.pressed.emit()
	assert_eq(hub.tab_id, RedlineHub.HOME, "Back on a page goes to REDLINE's home")
	assert_eq(UiKit.last_navigation, "")
	hub.back_button.pressed.emit()
	assert_eq(UiKit.last_navigation, Screen.LAUNCH, "and from there to the choice of game")

func test_focus_is_chained_on_every_page() -> void:
	await _open()
	for t: Array in RedlineHub.TABS:
		hub.show_tab(t[0])
		await get_tree().process_frame
		for c: Control in UiKit.focusables(hub):
			for side: NodePath in [c.focus_neighbor_top, c.focus_neighbor_bottom]:
				assert_true(c.get_node_or_null(side) is Control, "%s: %s" % [t[0], c.name])

func test_home_leads_everywhere() -> void:
	await _open(RedlineHub.HOME)
	assert_true(RedlineCareerHarness.button(hub, "Race").text == "Race", "one button to the next race")
	for go: Array in [["Go_Career", "career"], ["Go_QuickRace", "quick"], ["Go_Garage", "garage"], ["OwnerPage", "owner"]]:
		await _press(go[0])
		assert_eq(hub.tab_id, go[1])
		assert_eq(hub.bar.visible, go[1] == "garage", "only the garage has a row of pages")
		hub.back_button.pressed.emit()
	await _press("Go_Garage")
	await _press("Tab_paint")
	assert_eq(hub.tab_id, "paint")
	hub.back_button.pressed.emit()
	await _press("Go_Wifi")
	assert_true(UiKit.last_navigation.contains("host_join"))
	assert_eq(Net.next_mode, Redline.MODE, "the lobby opens with REDLINE chosen")
	Net.next_mode = ""
	await _press("Race")
	assert_eq(UiKit.last_navigation, RedlineHub.RACE)
	Redline.pending = {}

func test_free_ride_is_one_tap_from_the_start_button() -> void:
	await _open(RedlineHub.HOME)
	await _press("Go_FreeRide")
	assert_eq(hub.tab_id, "arcade")
	assert_eq(RedlineArcadeTab.choice["id"], RedlineFreeRide.ID)
	await _press("Race")
	assert_eq(Redline.pending[RedlineArcade.KEY], RedlineFreeRide.ID)
	assert_eq(UiKit.last_navigation, RedlineHub.RACE)
	Redline.pending = {}

func test_arcade_tiles_show_all_their_words() -> void:
	await _open(RedlineHub.HOME)
	await _press("Go_Arcade")
	for d in RedlineArcade.all():
		var tile := hub.find_child("Mode_" + d.id, true, false) as PictureTile
		for l: Label in [tile.title, tile.note]:
			var font := l.get_theme_font("font")
			var size := l.get_theme_font_size("font_size")
			for word in l.text.split(" "):
				assert_true(font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= l.size.x, "%s: '%s' is wider than its tile" % [d.id, word])
			var whole := font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= l.size.x
			assert_true(whole or l.get_line_count() > 1, "%s: '%s' is cut off" % [d.id, l.text])
			assert_eq(l.get_visible_line_count(), l.get_line_count(), "%s: '%s' has hidden lines" % [d.id, l.text])

func test_arcade_is_its_own_page() -> void:
	await _open(RedlineHub.HOME)
	await _press("Go_Arcade")
	assert_eq(hub.tab_id, "arcade")
	for d in RedlineArcade.all():
		await _press("Mode_" + d.id)
		assert_true(_texts().contains(d.how), d.id)
		assert_eq((hub.find_child("Rivals", true, false) as Control).is_visible_in_tree(), d.rivals_max > 0, d.id)
	await _press("Mode_knockout")
	(hub.find_child("Track", true, false).get_node("Next") as Button).pressed.emit()
	await _press("Race")
	assert_eq(Redline.pending[RedlineArcade.KEY], "knockout")
	assert_eq((Redline.pending["redline_field"] as Array).size(), Redline.pending["bots"])
	assert_eq(UiKit.last_navigation, RedlineHub.RACE)
	Redline.pending = {}
	hub.show_tab("quick")
	await _press("Race")
	assert_false(Redline.pending.has(RedlineArcade.KEY), "Quick Race stays a race")
	Redline.pending = {}
