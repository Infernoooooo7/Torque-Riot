extends TestCase
## Race mode R1 (0.12.0): Race in the lobby (with a lap count) and a Practice Race button.

func after_each() -> void:
	if Net.state != Net.State.OFFLINE:
		Net.leave("")
	Net.settings = {"mode": "scrap_brawl", "bots": 0, "bot_takeover": false}
	Prefs.set_value("profile", "practice_mode", "scrap_brawl")

func test_lobby_offers_race_with_laps() -> void:
	assert_eq(Net.host(47833), OK)
	var lobby: Control = load("res://src/ui/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var mode := lobby.find_child("Mode", true, false) as OptionButton
	var idx := -1
	for i in mode.item_count:
		if mode.get_item_text(i) == "Race":
			idx = i
	assert_true(idx >= 0, "Race in the mode list")
	mode.item_selected.emit(idx)
	assert_eq(Net.settings["mode"], "race")
	var laps := lobby.find_child("Laps", true, false) as SpinBox
	assert_true(laps != null, "laps control")
	laps.value = 5
	assert_eq(int(Net.settings["race_laps"]), 5)
	lobby.queue_free()

func test_practice_race_button_starts_a_race() -> void:
	var m: Control = load("res://src/ui/main_menu.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	(m.find_child("Race", true, false) as Button).pressed.emit()  # 2.0.1: tile, then Start
	(m.find_child("Start", true, false) as Button).pressed.emit()
	assert_true(UiKit.last_navigation.contains("drive_test"))
	assert_eq(str(Prefs.get_value("profile", "practice_mode")), "race")
	(m.find_child("Battle", true, false) as Button).pressed.emit()
	(m.find_child("Start", true, false) as Button).pressed.emit()
	assert_eq(str(Prefs.get_value("profile", "practice_mode")), "scrap_brawl", "Battle is a brawl")
	m.queue_free()
	Prefs.set_value("profile", "practice_mode", "race")
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await physics_frames(2)
	var s: MatchSession = d.get("session")
	assert_true(s.mode is RaceMode, "practice race runs Race mode")
	assert_true(s.arena is RaceTrack)
	d.queue_free()

func test_lobby_race_event_picks_cup_or_single_track() -> void:
	assert_eq(Net.host(47834), OK)
	var lobby: Control = load("res://src/ui/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var ev := lobby.find_child("RaceEvent", true, false) as OptionButton
	assert_true(ev != null, "race event picker")
	var single := -1
	var cup := -1
	for i in ev.item_count:
		if ev.get_item_text(i) == "Single race: Dune Sprint":  # exact: "Dune Sprint Reverse" exists too
			single = i
		if ev.get_item_text(i).contains("Riot Cup"):
			cup = i
	assert_true(single >= 0 and cup >= 0, "cup and single tracks listed")
	ev.item_selected.emit(single)
	assert_eq(str(Net.settings.get("cup", "")), "")
	assert_eq(str(Net.settings["track"]), "dune_sprint")
	ev.item_selected.emit(cup)
	assert_eq(str(Net.settings["cup"]), "riot_cup")
	assert_eq(int(Net.settings["cup_round"]), 0)
	lobby.queue_free()

func test_lobby_race_event_lists_every_cup() -> void:
	assert_eq(Net.host(47836), OK)
	var lobby: Control = load("res://src/ui/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var ev := lobby.find_child("RaceEvent", true, false) as OptionButton
	var idx := -1
	for i in ev.item_count:
		if ev.get_item_text(i).contains("Frontier Cup"):
			idx = i
	assert_true(idx >= 0, "Frontier Cup offered")
	ev.item_selected.emit(idx)
	assert_eq(str(Net.settings["cup"]), "frontier_cup")
	lobby.queue_free()

func test_lobby_race_event_offers_the_thunder_cup() -> void:
	assert_eq(Net.host(47837), OK)
	var lobby: Control = load("res://src/ui/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var ev := lobby.find_child("RaceEvent", true, false) as OptionButton
	var idx := -1
	for i in ev.item_count:
		if ev.get_item_text(i) == "Thunder Cup (4 races)":
			idx = i
	assert_true(idx >= 0, "Thunder Cup offered")
	for track: String in ["Dockside Hairpins", "Jungle Switchback", "Glacier Sweep", "Crater Rim"]:
		var found := false
		for i in ev.item_count:
			found = found or ev.get_item_text(i) == "Single race: " + track
		assert_true(found, "Single race: " + track)
	ev.item_selected.emit(idx)
	assert_eq(str(Net.settings["cup"]), "thunder_cup")
	assert_eq(int(Net.settings["cup_round"]), 0)
	lobby.queue_free()
