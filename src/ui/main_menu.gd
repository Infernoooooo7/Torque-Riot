extends Screen
## Main menu: Practice, Practice Race, Multiplayer (LAN), Garage, Settings, Credits, Quit.

const PRACTICE := "res://src/main/drive_test.tscn"
const MULTIPLAYER := "res://src/ui/host_join.tscn"
const GARAGE := "res://src/ui/garage.tscn"
const SETTINGS := "res://src/ui/settings.tscn"
const CREDITS := "res://src/ui/credits.tscn"
const PROFILE := "res://src/ui/profile.tscn"
const UPDATE_DIALOG := "res://src/ui/update_dialog.tscn"
const MENU_BUTTON := Vector2(520, 64)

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
	var chip := UiKit.button(body, Prefs.driver_name(), func() -> void: UiKit.go(self, PROFILE), "ProfileChip")
	chip.icon = AvatarArt.make(int(Prefs.get_value("profile", "avatar")))
	chip.expand_icon = true
	if not Net.last_message.is_empty():
		UiKit.label(body, Net.last_message, "Message")
		Net.last_message = ""
	var names: Array = []
	var map_ids: Array = Array(GreyboxArena.MAPS) + [GreyboxArena.RANDOM]
	for id: String in map_ids:
		names.append("Map: Random" if id == GreyboxArena.RANDOM else "Map: " + GreyboxArena.load_theme(id).display_name)
	var map := UiKit.options(names, maxi(0, map_ids.find(str(Prefs.get_value("profile", "practice_map")))),
		func(i: int) -> void: Prefs.set_value("profile", "practice_map", map_ids[i]))
	map.name = "PracticeMap"
	UiKit.button(body, "Practice (with bots)", func() -> void:
		Prefs.set_value("profile", "practice_mode", "scrap_brawl")
		UiKit.go(self, PRACTICE), "Practice", "PrimaryButton")
	UiKit.button(body, "Practice Race (with bots)", func() -> void:
		Prefs.set_value("profile", "practice_mode", "race")
		UiKit.go(self, PRACTICE), "PracticeRace")
	body.add_child(map)  # under the Practice buttons: the venue for both
	var bots := UiKit.options(BotDifficulty.IDS.map(func(d: String) -> String: return "Bots: " + BotDifficulty.get_def(d).display_name),
		maxi(0, BotDifficulty.IDS.find(str(Prefs.get_value("profile", "bot_difficulty")))),
		func(i: int) -> void: Prefs.set_value("profile", "bot_difficulty", BotDifficulty.IDS[i]))
	bots.name = "PracticeBots"
	body.add_child(bots)
	var cup_list := RaceMode.cups()
	var cup := UiKit.options(cup_list.map(func(c: CupDef) -> String: return "Race: " + c.display_name),
		maxi(0, cup_list.map(func(c: CupDef) -> String: return str(c.id)).find(str(Prefs.get_value("profile", "practice_cup")))),
		func(i: int) -> void: Prefs.set_value("profile", "practice_cup", str(cup_list[i].id)))
	cup.name = "PracticeCup"
	body.add_child(cup)
	UiKit.button(body, "Multiplayer (LAN)", func() -> void: UiKit.go(self, MULTIPLAYER), "Multiplayer")
	UiKit.button(body, "Garage", func() -> void: UiKit.go(self, GARAGE), "Garage")
	UiKit.button(body, "Settings", func() -> void: UiKit.go(self, SETTINGS), "Settings")
	UiKit.button(body, "Credits", func() -> void: UiKit.go(self, CREDITS), "Credits")
	UiKit.button(body, "Quit", func() -> void: get_tree().quit(), "Quit")
	# A centred column, not full-width bars.
	for c in body.get_children():
		if c is Button or c is OptionButton:
			(c as Button).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN  # left column; the car shows on the right
			(c as Button).custom_minimum_size = MENU_BUTTON
