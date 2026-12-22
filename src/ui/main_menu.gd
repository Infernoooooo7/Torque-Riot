extends Screen
## Main menu: Practice, Race, Time Trial, Daily Challenge, Multiplayer (LAN), Garage, Settings, Credits, Quit.

const PRACTICE := "res://src/main/drive_test.tscn"
const MULTIPLAYER := "res://src/ui/host_join.tscn"
const GARAGE := "res://src/ui/garage.tscn"
const SETTINGS := "res://src/ui/settings.tscn"
const CREDITS := "res://src/ui/credits.tscn"
const PROFILE := "res://src/ui/profile.tscn"
const UPDATE_DIALOG := "res://src/ui/update_dialog.tscn"
const REDLINE_CELL := Vector2(330, 116)
const MENU_COLUMNS := 2
const MENU_CELL := Vector2(300, 60)
const DRIVER_CHIP_W := 240.0
const MENU_GAP := 4.0  ## the grid's default column gap

const SCRIM_ALPHA := 0.35  ## the 3D backdrop shows through

func _init() -> void:
	title_text = "TORQUE RIOT"
	see_through = true

func _ready() -> void:
	add_child(MenuBackdrop.new())  # animated 3D scene behind the menu
	super._ready()
	(get_node("Backdrop") as CanvasItem).self_modulate.a = SCRIM_ALPHA
	if Updater.should_check_on_launch(OS.has_feature("android"), bool(Prefs.get_value("profile", "update_check"))):
		Updater.launch_checked = true  # once per run, quietly: only an available update shows anything
		var up := Updater.new()
		add_child(up)
		up.checked.connect(func(info: Dictionary) -> void:
			up.queue_free()
			if info.has("version"):
				var d: Screen = load(UPDATE_DIALOG).instantiate()
				d.set("info", info)
				add_child(d))
		up.check()

func build() -> void:
	var title := header.get_node("Title") as Label
	title.theme_type_variation = "TitleLabel"
	# The driver chip sits beside the title (1.0.6: frees a row so the menu still fits without scrolling).
	var chip := UiKit.button(header, Prefs.driver_name(), func() -> void: UiKit.go(self, PROFILE), "ProfileChip")
	chip.icon = AvatarArt.make(int(Prefs.get_value("profile", "avatar")))
	chip.expand_icon = true
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.custom_minimum_size = Vector2(DRIVER_CHIP_W, MENU_CELL.y)
	if not Net.last_message.is_empty():
		UiKit.label(body, Net.last_message, "Message")
		Net.last_message = ""
	_redline_button()
	# Two compact grids so everything fits a phone screen without scrolling (0.13.0): what to do, then
	# the practice options. The car shows on the right.
	var actions := GridContainer.new()
	actions.name = "MenuButtons"
	actions.columns = MENU_COLUMNS
	body.add_child(actions)
	UiKit.button(actions, "Practice", func() -> void:
		Prefs.set_value("profile", "practice_mode", "scrap_brawl")
		UiKit.go(self, PRACTICE), "Practice", "PrimaryButton")
	UiKit.button(actions, "Race", func() -> void:
		Prefs.set_value("profile", "practice_mode", "race")
		UiKit.go(self, PRACTICE), "PracticeRace")
	UiKit.button(actions, "Time Trial", func() -> void:
		Prefs.set_value("profile", "practice_mode", "time_trial")
		UiKit.go(self, PRACTICE), "TimeTrial")
	UiKit.button(actions, "Daily Challenge", func() -> void: UiKit.go(self, DailyChallenge.CARD_SCENE), "DailyChallenge")
	UiKit.button(actions, "Multiplayer (LAN)", func() -> void: UiKit.go(self, MULTIPLAYER), "Multiplayer")
	UiKit.button(actions, "Garage", func() -> void: UiKit.go(self, GARAGE), "Garage")
	UiKit.button(actions, "Settings", func() -> void: UiKit.go(self, SETTINGS), "Settings")
	UiKit.button(actions, "Credits", func() -> void: UiKit.go(self, CREDITS), "Credits")
	var options := GridContainer.new()
	options.name = "PracticeOptions"
	options.columns = MENU_COLUMNS
	body.add_child(options)
	var names: Array = []
	var map_ids: Array = Array(GreyboxArena.MAPS) + [GreyboxArena.RANDOM]
	for id: String in map_ids:
		names.append("Map: Random" if id == GreyboxArena.RANDOM else "Map: " + GreyboxArena.load_theme(id).display_name)
	var map := UiKit.options(names, maxi(0, map_ids.find(str(Prefs.get_value("profile", "practice_map")))),
		func(i: int) -> void: Prefs.set_value("profile", "practice_map", map_ids[i]))
	map.name = "PracticeMap"
	options.add_child(map)
	var bots := UiKit.options(BotDifficulty.IDS.map(func(d: String) -> String: return "Bots: " + BotDifficulty.get_def(d).display_name),
		maxi(0, BotDifficulty.IDS.find(str(Prefs.get_value("profile", "bot_difficulty")))),
		func(i: int) -> void: Prefs.set_value("profile", "bot_difficulty", BotDifficulty.IDS[i]))
	bots.name = "PracticeBots"
	options.add_child(bots)
	var cup_list := RaceMode.cups()
	var cup := UiKit.options(cup_list.map(func(c: CupDef) -> String: return "Race: " + c.display_name),
		maxi(0, cup_list.map(func(c: CupDef) -> String: return str(c.id)).find(str(Prefs.get_value("profile", "practice_cup")))),
		func(i: int) -> void: Prefs.set_value("profile", "practice_cup", str(cup_list[i].id)))
	cup.name = "PracticeCup"
	options.add_child(cup)
	var weather := UiKit.options(RaceMode.WEATHER_NAMES.map(func(w: String) -> String: return "Weather: " + w),
		maxi(0, RaceMode.WEATHERS.find(str(Prefs.get_value("profile", "race_weather")))),
		func(i: int) -> void: Prefs.set_value("profile", "race_weather", RaceMode.WEATHERS[i]))
	weather.name = "PracticeWeather"
	options.add_child(weather)
	var track_ids: Array = []
	var files := Array(DirAccess.get_files_at("res://data/tracks"))
	files.sort()
	for f: String in files:
		if f.ends_with(".tres"):
			track_ids.append(f.get_basename())
	var tt := UiKit.options(track_ids.map(func(id: String) -> String:
			return "Trial: " + (load("res://data/tracks/%s.tres" % id) as TrackDef).display_name),
		maxi(0, track_ids.find(str(Prefs.get_value("profile", "practice_track")))),
		func(i: int) -> void: Prefs.set_value("profile", "practice_track", track_ids[i]))
	tt.name = "PracticeTrack"
	options.add_child(tt)
	# Quit takes the free cell beside the last picker (Daily Challenge, post-1.0, took its row).
	UiKit.button(options, "Quit", func() -> void: get_tree().quit(), "Quit")
	for grid: GridContainer in [actions, options]:
		grid.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN  # left side; the car shows on the right
		for c in grid.get_children():
			(c as Control).custom_minimum_size = MENU_CELL

## REDLINE (2.0): a big button over the car at the bottom right, outside the column, so the menu
## keeps every other button and still fits a phone without scrolling.
func _redline_button() -> void:
	var b := RedlineTab.button(frame, "", "Redline", func() -> void:
		Audio.play_ui("ui_confirm")
		UiKit.go(self, RedlineHub.SCENE), "RlPrimaryButton", REDLINE_CELL)
	b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_left = -REDLINE_CELL.x
	b.offset_top = -REDLINE_CELL.y
	b.offset_right = 0.0
	b.offset_bottom = 0.0
	var box := RedlineTab.inside(b, true)
	RedlineTab.text(box, "REDLINE", "RlCarLabel")
	RedlineTab.text(box, "Real cars, nitro and upgrades", "RlTextLabel")
