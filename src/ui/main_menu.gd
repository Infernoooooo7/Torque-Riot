extends Screen
## RIOT's home (2.0.1): your car in the middle, five picture tiles along the bottom (Battle, Race, Time
## Trial, Daily, Wi-Fi). The chosen tile's own options stand in the left panel with one big Start.

const PRACTICE := "res://src/main/drive_test.tscn"
const MULTIPLAYER := "res://src/ui/host_join.tscn"
const LOBBY := "res://src/ui/lobby.tscn"
const GARAGE := "res://src/ui/garage.tscn"
const SETTINGS := "res://src/ui/settings.tscn"
const PROFILE := "res://src/ui/profile.tscn"
const PANEL_W := 440.0
const TILES_H := 122.0
const GAP := 12.0
const START_H := 72.0
const HEAD_H := 56.0
const CHIP_W := 220.0
const GARAGE_BUTTON := Vector2(200, 60)
const SCRIM_ALPHA := 0.0  ## the 3D backdrop stands in full light; the panels bring their own glass
## [id, node name, name, line under it]
const MODES: Array = [["battle", "Battle", "Battle", "Smash your rivals"], ["race", "Race", "Race", "Cups with guns"],
	["trial", "TimeTrial", "Time Trial", "Beat your ghost"], ["daily", "DailyChallenge", "Daily", "A new race every day"],
	["wifi", "Multiplayer", "Wi-Fi", "Play with friends"]]

var mode_id: String = ""
var tiles: Dictionary = {}  ## id -> PictureTile
var panel: VBoxContainer
var stage: Control
var message: Label

func _init() -> void:
	title_text = "RIOT"
	back_target = LAUNCH
	see_through = true
	is_home = true

const PLAIN_NOTE := "Simple page: the game closed here before. Settings > Copy phone report tells why."
var _bare: bool = false  ## the game died on the plain page too: words and buttons only

func _ready() -> void:
	_bare = BlackBox.care("main_menu") >= BlackBox.BARE
	if not _bare:
		add_child(MenuBackdrop.for_home(BlackBox.died_on("main_menu")))  # your car on a turntable behind the menu
	super._ready()
	(get_node("Backdrop") as CanvasItem).self_modulate.a = 1.0 if _bare else SCRIM_ALPHA
	if not _bare:
		Updater.check_on_launch(self)

func build() -> void:
	back_button.text = "‹ Games"
	back_button.theme_type_variation = "MenuButton2"
	back_button.custom_minimum_size = Vector2(130, HEAD_H)
	(header.get_node("Title") as Label).theme_type_variation = "MenuTitleLabel"
	RedlineTab.spacer(header)
	var words := PLAIN_NOTE if Net.last_message.is_empty() and BlackBox.died_on("main_menu") else Net.last_message
	message = RedlineTab.text(header, words, "MenuTextLabel", "Message")
	message.visible = not words.is_empty()
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Net.last_message = ""
	var chip := UiKit.button(header, Prefs.driver_name(), func() -> void: UiKit.go(self, PROFILE), "ProfileChip", "MenuButton2")
	chip.icon = AvatarArt.make(int(Prefs.get_value("profile", "avatar"))) if not _bare else null
	chip.expand_icon = true
	chip.custom_minimum_size = Vector2(CHIP_W, HEAD_H)
	UiKit.icon_button(header, "gear", "Settings", func() -> void: UiKit.go(self, SETTINGS))
	(body.get_parent() as Control).visible = false  # this page fills the screen instead of scrolling
	stage = Control.new()
	stage.name = "Stage"
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := header.get_parent()
	col.add_child(stage)
	var glass := PanelContainer.new()
	glass.name = "Options"
	glass.theme_type_variation = "MenuGlassPanel"
	glass.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	glass.offset_right = PANEL_W
	stage.add_child(glass)
	panel = RedlineTab.column(glass)
	panel.name = "PracticeOptions"
	_car_corner()
	var row := RedlineTab.row(col, "MenuButtons")
	row.custom_minimum_size.y = TILES_H
	for m: Array in MODES:
		var t := PictureTile.make(row, m[1], m[2], m[3], MenuArt.pic("mode_" + str(m[0])) if not _bare else null, choose.bind(m[0]))
		t.toggle_mode = true
		t.dim_unless_pressed = true
		tiles[m[0]] = t
	var start := str(Prefs.get_value("profile", "menu_mode"))
	choose(start if tiles.has(start) else "battle", false)

## The cursor (gamepad, keyboard) starts on the big button.
func first_focus() -> Control:
	return panel.get_child(-1) as Control

## Name of the car on the turntable and the way to change it.
func _car_corner() -> void:
	var col := RedlineTab.column(stage, true)
	col.name = "MyCar"
	col.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var cars := Prefs.GARAGE.CARS
	var i := posmod(int(Prefs.get_value("profile", "car")), cars.count())
	for part: Array in [[cars.names[i], "MenuTitleLabel"], [cars.taglines[i], "MenuTileSmallLabel"]]:
		RedlineTab.text(col, part[0], part[1]).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var b := UiKit.button(col, "Garage", func() -> void: UiKit.go(self, GARAGE), "Garage", "MenuButton2")
	b.custom_minimum_size = GARAGE_BUTTON
	b.size_flags_horizontal = Control.SIZE_SHRINK_END

func choose(id: String, by_hand: bool = true) -> void:
	for k: String in tiles:
		(tiles[k] as PictureTile).set_pressed_no_signal(k == id)
		(tiles[k] as PictureTile).queue_redraw()
	if id == mode_id:
		return
	mode_id = id
	if by_hand:
		Audio.play_ui("ui_tick")
		Prefs.set_value("profile", "menu_mode", id)
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()
	match id:
		"battle": _battle()
		"race": _race()
		"trial": _trial()
		"daily": _daily()
		"wifi": _wifi()
	if by_hand:
		UiKit.auto_focus(self)
		if not Prefs.reduced_motion():
			panel.modulate.a = 0.0
			panel.create_tween().tween_property(panel, "modulate:a", 1.0, ENTER_S)
			UiMotion.arrive.call_deferred(panel)

func _heading(name_text: String, note: String) -> void:
	RedlineTab.text(panel, name_text, "MenuTitleLabel", "ModeName")
	RedlineTab.text(panel, note, "MenuDimLabel", "ModeNote", true)

func _start(text: String, on_press: Callable, node_name: String = "Start") -> Button:
	RedlineTab.spacer(panel)
	var b := UiKit.button(panel, text, on_press, node_name, "MenuPlayButton")
	b.custom_minimum_size = Vector2(0, START_H)
	return b

func play(practice_mode: String) -> void:
	Prefs.set_value("profile", "practice_mode", practice_mode)
	UiKit.go(self, PRACTICE)

func _battle() -> void:
	_heading("Battle", "Smash the most karts before time runs out.")
	_map_picker("Map")
	_bots(panel)
	_start("Start battle", play.bind("scrap_brawl"))

func _race() -> void:
	_heading("Race", "Four races, and the points add up.")
	var cups := RaceMode.cups()
	Picker.make(panel, "PracticeCup", "Cup", cups.map(func(c: CupDef) -> String: return c.display_name),
		_index(cups.map(func(c: CupDef) -> String: return str(c.id)), "practice_cup"),
		func(i: int) -> void: Prefs.set_value("profile", "practice_cup", str(cups[i].id)),
		cups.map(func(c: CupDef) -> Texture2D: return MenuArt.map(c.maps[0])) if not _bare else [])
	var two := RedlineTab.row(panel)
	Picker.make(two, "PracticeWeather", "Weather", RaceMode.WEATHER_NAMES, _index(RaceMode.WEATHERS, "race_weather"),
		func(i: int) -> void: Prefs.set_value("profile", "race_weather", RaceMode.WEATHERS[i]))
	_bots(two)
	_start("Start cup", play.bind("race"))

func _trial() -> void:
	_heading("Time Trial", "Alone on the track against your own best lap.")
	_map_picker("Scenery")
	var ids: Array = []
	var files := Array(DirAccess.get_files_at("res://data/tracks"))
	files.sort()
	for f: String in files:
		if f.trim_suffix(".remap").ends_with(".tres"):
			ids.append(f.trim_suffix(".remap").get_basename())
	Picker.make(panel, "PracticeTrack", "Track", ids.map(func(id: String) -> String:
			return (load("res://data/tracks/%s.tres" % id) as TrackDef).display_name),
		_index(ids, "practice_track"), func(i: int) -> void: Prefs.set_value("profile", "practice_track", ids[i]))
	_start("Start time trial", play.bind("time_trial"))

func _daily() -> void:
	var date := DailyChallenge.today()
	var ch := DailyChallenge.pick(date)
	var state := DailyChallenge.load_state()
	var track := load("res://data/tracks/%s.tres" % ch["track"]) as TrackDef
	_heading("Daily Challenge", "The same race for everybody, new every day.")
	var best := DailyChallenge.best_on(state, date)
	var facts := RedlineTab.column(panel, true)
	for r: Array in [["Track", "%s, %d laps" % [track.display_name, int(ch["laps"])]], ["Car", Prefs.GARAGE.CARS.names[int(ch["car"])]],
			["Gold time", RacePanel._clock(float(ch["gold"]))], ["Your best today", RacePanel._clock(best) if best > 0.0 else "none yet"],
			["Days in a row", str(DailyChallenge.streak_on(state, date))]]:
		var h := RedlineTab.row(facts)
		RedlineTab.text(h, r[0], "MenuDimLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		RedlineTab.text(h, r[1], "MenuValueLabel")
	_start("Start daily race", func() -> void:
		DailyChallenge.pending = ch.duplicate()
		UiKit.go(self, PRACTICE))

func _wifi() -> void:
	# After a REDLINE lobby, hosting from RIOT means karts again.
	Net.next_mode = "scrap_brawl" if str(Net.settings.get("mode", "")) == Redline.MODE else ""
	_heading("Wi-Fi", "Up to %d players on the same Wi-Fi or hotspot. One phone hosts, the others join." % NetConstants.MAX_KARTS)
	RedlineTab.spacer(panel)
	var join := UiKit.button(panel, "Join a game", func() -> void: UiKit.go(self, MULTIPLAYER), "JoinGame", "MenuButton2")
	join.custom_minimum_size = Vector2(0, START_H)
	var host := UiKit.button(panel, "Host a game", func() -> void:
		if Net.host() == OK:
			UiKit.go(self, LOBBY)
		else:
			message.text = Net.last_message
			message.visible = true, "HostGame", "MenuPlayButton")
	host.custom_minimum_size = Vector2(0, START_H)

func _map_picker(caption: String) -> void:
	var ids: Array = Array(GreyboxArena.MAPS) + [GreyboxArena.RANDOM]
	Picker.make(panel, "PracticeMap", caption,
		ids.map(func(id: String) -> String: return "Random" if id == GreyboxArena.RANDOM else GreyboxArena.load_theme(id).display_name),
		_index(ids, "practice_map"), func(i: int) -> void: Prefs.set_value("profile", "practice_map", ids[i]),
		ids.map(func(id: String) -> Texture2D: return MenuArt.pic("mode_battle") if id == GreyboxArena.RANDOM else MenuArt.map(id)) if not _bare else [])

func _bots(parent: Control) -> void:
	Picker.make(parent, "PracticeBots", "Rivals", BotDifficulty.IDS.map(func(d: String) -> String: return BotDifficulty.get_def(d).display_name),
		_index(BotDifficulty.IDS, "bot_difficulty"), func(i: int) -> void: Prefs.set_value("profile", "bot_difficulty", BotDifficulty.IDS[i]))

func _index(ids: Array, pref: String) -> int:
	return maxi(0, ids.find(str(Prefs.get_value("profile", pref))))
