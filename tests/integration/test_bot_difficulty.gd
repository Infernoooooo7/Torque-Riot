extends TestCase
## 0.12.5: bot difficulty Easy / Normal / Hard (lobby "bot_difficulty", Practice from the main menu).
## Normal = the bots as they were. Easy: the older brain, a throttle cap, slow reactions before firing,
## careful in bends. Hard: instant reactions and later braking.

func _init() -> void:
	timeout_s = 600.0

func after_each() -> void:
	if Net.state != Net.State.OFFLINE:
		Net.leave("")
	Net.settings = {"mode": "scrap_brawl", "bots": 0, "bot_takeover": false}
	Prefs.set_value("profile", "bot_difficulty", "normal")

func test_difficulties_are_ordered_and_normal_is_unchanged() -> void:
	var e := BotDifficulty.get_def("easy")
	var n := BotDifficulty.get_def("normal")
	var h := BotDifficulty.get_def("hard")
	assert_lt(e.throttle_cap, n.throttle_cap + 0.001)
	assert_gt(e.reaction_s, n.reaction_s)
	assert_gt(n.reaction_s, h.reaction_s - 0.001)
	assert_lt(e.corner_speed, n.corner_speed)
	assert_gt(h.corner_speed, n.corner_speed)
	assert_eq(n.level, 2)
	assert_near(n.throttle_cap, 1.0, 0.001, "normal: as before")
	assert_near(n.reaction_s, 0.0, 0.001, "normal: as before")
	assert_near(n.corner_speed, BotDriver.RACE_CORNER_SPEED, 0.001, "normal: as before")
	assert_eq(BotDifficulty.get_def("nonsense"), n, "unknown -> normal")

func test_session_hands_bots_their_difficulty() -> void:
	var s := CombatHarness.session(self, {"bots": 2, "bot_difficulty": "easy"})
	for id: int in s._bots:
		var b: BotDriver = s._bots[id]
		assert_eq(b.level, BotDifficulty.get_def("easy").level)
		assert_near(b.throttle_cap, BotDifficulty.get_def("easy").throttle_cap, 0.001)
	s.queue_free()

func test_hard_bots_beat_easy_bots_in_a_race() -> void:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 1, "bots": 6, "sidearm": false, "seed": 3})
	var hard := []
	var i := 0
	for id: int in s._bots:
		var diff := "hard" if i % 2 == 0 else "easy"
		(s._bots[id] as BotDriver).apply_difficulty(BotDifficulty.get_def(diff))
		if diff == "hard":
			hard.append(id)
		i += 1
	var fin := CombatHarness.count_events(s, "race_finish")
	var n := 0
	while fin.size() < 6 and n < 60 * 150:
		await physics_frames(30)
		n += 30
	var hard_places := 0
	var easy_places := 0
	for f: Array in fin:
		if hard.has(int(f[0])):
			hard_places += int(f[1])
		else:
			easy_places += int(f[1])
	assert_eq(fin.size(), 6, "everyone finished")
	assert_lt(hard_places, easy_places, "hard bots place better (hard %d vs easy %d)" % [hard_places, easy_places])
	s.queue_free()

func test_lobby_and_practice_pick_the_difficulty() -> void:
	assert_eq(Net.host(47835), OK)
	var lobby: Control = load("res://src/ui/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var opt := lobby.find_child("BotDifficulty", true, false) as OptionButton
	assert_true(opt != null, "lobby: bot difficulty")
	opt.item_selected.emit(2)
	assert_eq(str(Net.settings["bot_difficulty"]), "hard")
	lobby.queue_free()
	var m: Control = load("res://src/ui/main_menu.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	(m.find_child("Battle", true, false) as Button).pressed.emit()
	var popt := m.find_child("PracticeBots", true, false) as Picker
	assert_true(popt != null, "menu: practice bot difficulty")
	popt.item_selected.emit(0)
	assert_eq(str(Prefs.get_value("profile", "bot_difficulty")), "easy")
	m.queue_free()
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await physics_frames(2)
	var s: MatchSession = d.get("session")
	assert_eq(str(s.settings.get("bot_difficulty", "")), "easy", "practice uses it")
	d.queue_free()
