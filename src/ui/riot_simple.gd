class_name RiotSimple
extends Screen
## RIOT's home on a phone where the usual one closed the game (2.17.1): the same modes, made only of what the
## Settings page is made of, which works there: no 3D, tiles, pickers or profile picture. Nothing here may come
## from main_menu.gd (tests/integration/test_riot_simple.gd). BlackBox.stand_in leads here.

const PRACTICE := "res://src/main/drive_test.tscn"
const MULTIPLAYER := "res://src/ui/host_join.tscn"
const LOBBY := "res://src/ui/lobby.tscn"
const GARAGE := "res://src/ui/garage.tscn"
const PROFILE := "res://src/ui/profile.tscn"
const SETTINGS := "res://src/ui/settings.tscn"
const MORE_W := 200.0
const MODES: Array = [["battle", "Battle"], ["race", "Race"], ["trial", "Time Trial"], ["daily", "Daily"], ["wifi", "Wi-Fi"]]

var mode_id: String = ""
var content: VBoxContainer
var mode_buttons: Dictionary = {}
var status: Label

func _init() -> void:
	title_text = "RIOT"
	back_target = LAUNCH
	is_home = true

func build() -> void:
	var rail := UiKit.rail(self)
	for m: Array in MODES:
		mode_buttons[m[0]] = UiKit.rail_button(rail, m[1], "Mode_" + str(m[0]), show_mode.bind(m[0]))
	content = VBoxContainer.new()
	content.name = "Content"
	body.add_child(content)
	var start := str(Prefs.get_value("profile", "menu_mode"))
	show_mode(start if mode_buttons.has(start) else "battle", false)

func first_focus() -> Control:
	return mode_buttons.get(mode_id)

func show_mode(id: String, focus: bool = true) -> void:
	mode_id = id
	Prefs.set_value("profile", "menu_mode", id)
	for k: String in mode_buttons:
		(mode_buttons[k] as Button).set_pressed_no_signal(k == id)
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	match id:
		"battle": _battle()
		"race": _race()
		"trial": _trial()
		"daily": _daily()
		"wifi": _wifi()
	_more()
	(body.get_parent() as ScrollContainer).scroll_vertical = 0
	if focus:
		refocus(mode_buttons[id])

func play(practice_mode: String) -> void:
	Prefs.set_value("profile", "practice_mode", practice_mode)
	UiKit.go(self, PRACTICE)

## A row with a list; the choice is kept under `pref`.
func _pick(card: Control, caption: String, ids: Array, names: Array, pref: String) -> void:
	var o := UiKit.options(names, maxi(0, ids.find(str(Prefs.get_value("profile", pref)))),
		func(i: int) -> void: Prefs.set_value("profile", pref, ids[i]))
	o.name = "Pick_" + pref
	UiKit.row(card, caption, o)

func _maps(card: Control, caption: String) -> void:
	var ids: Array = Array(GreyboxArena.MAPS) + [GreyboxArena.RANDOM]
	_pick(card, caption, ids, ids.map(func(id: String) -> String:
		return "Random" if id == GreyboxArena.RANDOM else GreyboxArena.load_theme(id).display_name), "practice_map")

func _rivals(card: Control) -> void:
	_pick(card, "Rivals", BotDifficulty.IDS, BotDifficulty.IDS.map(func(d: String) -> String:
		return BotDifficulty.get_def(d).display_name), "bot_difficulty")

func _battle() -> void:
	var card := UiKit.group(content, "Battle")
	UiKit.note(card, "Smash the most karts before time runs out.")
	_maps(card, "Map")
	_rivals(card)
	UiKit.button(card, "Start battle", play.bind("scrap_brawl"), "Start", "PrimaryButton")

func _race() -> void:
	var card := UiKit.group(content, "Race")
	UiKit.note(card, "Four races, and the points add up.")
	var cups := RaceMode.cups()
	_pick(card, "Cup", cups.map(func(c: CupDef) -> String: return str(c.id)),
		cups.map(func(c: CupDef) -> String: return c.display_name), "practice_cup")
	_pick(card, "Weather", Array(RaceMode.WEATHERS), Array(RaceMode.WEATHER_NAMES), "race_weather")
	_rivals(card)
	UiKit.button(card, "Start cup", play.bind("race"), "Start", "PrimaryButton")

func _trial() -> void:
	var card := UiKit.group(content, "Time Trial")
	UiKit.note(card, "Alone on the track against your own best lap.")
	_maps(card, "Scenery")
	var ids: Array = []
	for f in ResourceLoader.list_directory("res://data/tracks"):
		if f.ends_with(".tres"):
			ids.append(f.get_basename())
	ids.sort()
	_pick(card, "Track", ids, ids.map(func(id: String) -> String:
		return (load("res://data/tracks/%s.tres" % id) as TrackDef).display_name), "practice_track")
	UiKit.button(card, "Start time trial", play.bind("time_trial"), "Start", "PrimaryButton")

func _daily() -> void:
	var ch := DailyChallenge.pick(DailyChallenge.today())
	var card := UiKit.group(content, "Daily Challenge")
	UiKit.note(card, "The same race for everybody, new every day: %s, %d laps, %s." % [
		(load("res://data/tracks/%s.tres" % ch["track"]) as TrackDef).display_name, int(ch["laps"]), Prefs.GARAGE.CARS.names[int(ch["car"])]])
	UiKit.button(card, "Start daily race", func() -> void:
		DailyChallenge.pending = ch.duplicate()
		UiKit.go(self, PRACTICE), "Start", "PrimaryButton")

func _wifi() -> void:
	# After a REDLINE lobby, hosting from RIOT means karts again.
	Net.next_mode = "scrap_brawl" if str(Net.settings.get("mode", "")) == Redline.MODE else ""
	var card := UiKit.group(content, "Wi-Fi")
	status = UiKit.note(card, "Up to %d players on the same Wi-Fi or hotspot. One phone hosts, the others join." % NetConstants.MAX_KARTS, "Status")
	UiKit.button(card, "Host a game", func() -> void:
		if Net.host() == OK:
			UiKit.go(self, LOBBY)
		else:
			status.text = Net.last_message, "HostGame", "PrimaryButton")
	UiKit.button(card, "Join a game", func() -> void: UiKit.go(self, MULTIPLAYER), "JoinGame")

func _more() -> void:
	var card := UiKit.group(content, "More")
	var row := UiKit.hbox(card)
	for b: Array in [["Garage", GARAGE], ["Profile", PROFILE], ["Settings", SETTINGS]]:
		UiKit.button(row, b[0], func() -> void: UiKit.go(self, b[1]), b[0]).custom_minimum_size.x = MORE_W
	UiKit.note(card, "This is RIOT's simple page: the usual one closed the game on this phone.", "Why")
	UiKit.button(card, "Try the usual page", func() -> void:
		BlackBox.trying = "main_menu"
		UiKit.go(self, MENU), "TryUsual")
