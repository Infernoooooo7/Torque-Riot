extends TestCase
## Daily Challenge (post-1.0): main menu > Daily Challenge opens the card; Start runs one race vs
## bots on the challenge's circuit, car, weather and laps (the garage car stays saved as it was);
## the local player's finish is the day's time (best of the day, streak) and the results say so.

const DATE := "2026-12-16"
const GARAGE_CAR := 3

func _init() -> void:
	timeout_s = 300.0

func before_each() -> void:
	Prefs.set_value("profile", "daily", {})
	Prefs.set_value("profile", "car", GARAGE_CAR)
	Prefs.set_value("profile", "howto_seen", 99)  # no controls card over the race
	DailyChallenge.pending = {}

func after_each() -> void:
	Prefs.set_value("profile", "daily", {})
	Prefs.set_value("profile", "car", 0)
	Prefs.set_value("profile", "howto_seen", 0)
	DailyChallenge.pending = {}
	DailyChallenge.today_override = ""
	RaceMode.practice_next = {}

func _texts(root: Node) -> String:
	var text := ""
	for l: Label in root.find_children("*", "Label", true, false):
		text += l.text + "\n"
	return text

## A date whose challenge car differs from the saved garage car (so the swap is visible).
func _date_with_other_car() -> String:
	var day := Time.get_unix_time_from_datetime_string(DATE)
	for i in 60:
		var d := Time.get_date_string_from_unix_time(day + i * DailyChallenge.DAY_S)
		if int(DailyChallenge.pick(d)["car"]) != GARAGE_CAR:
			return d
	return DATE

func test_menu_tile_shows_and_starts_today() -> void:
	var m: Screen = load("res://src/ui/main_menu.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	var b := m.find_child("DailyChallenge", true, false) as Button
	assert_true(b != null, "Daily Challenge button")
	b.pressed.emit()
	var ch := DailyChallenge.pick(DailyChallenge.today())
	var shown := ""
	for l: Label in m.get("panel").find_children("*", "Label", true, false):
		shown += l.text + "|"
	for want: String in [(load("res://data/tracks/%s.tres" % ch["track"]) as TrackDef).display_name, Prefs.GARAGE.CARS.names[int(ch["car"])],
			RacePanel._clock(float(ch["gold"]))]:
		assert_true(shown.contains(want), "%s in %s" % [want, shown])
	(m.find_child("Start", true, false) as Button).pressed.emit()
	assert_eq(str(DailyChallenge.pending["track"]), str(ch["track"]))
	assert_true(UiKit.last_navigation.contains("drive_test"))
	DailyChallenge.pending = {}
	m.queue_free()

func test_card_shows_today_and_back_returns() -> void:
	DailyChallenge.today_override = DATE
	DailyChallenge.save_finish(DATE, 83.4)
	var c := DailyChallenge.pick(DATE)
	var card: Screen = load(DailyChallenge.CARD_SCENE).instantiate()
	add_child(card)
	await get_tree().process_frame
	var text := _texts(card)
	var track_name := (load("res://data/tracks/%s.tres" % c["track"]) as TrackDef).display_name
	assert_true(text.contains(track_name), "track: " + text)
	assert_true(text.contains(Prefs.GARAGE.CARS.names[int(c["car"])]), "car")
	assert_true(text.contains(RaceMode.WEATHER_NAMES[RaceMode.WEATHERS.find(c["weather"])]), "weather")
	assert_true(text.contains("%d laps" % int(c["laps"])), "laps")
	assert_true(text.contains(RacePanel._clock(float(c["gold"]))), "gold target")
	assert_true(text.contains(RacePanel._clock(83.4)), "your best today")
	assert_eq((card.find_child("Value_Streak", true, false) as Label).text, "1 day", "streak")
	assert_true(card.find_child("Start", true, false) is Button, "Start")
	card.back_button.pressed.emit()
	assert_eq(UiKit.last_navigation, Screen.MENU)
	card.queue_free()

func test_start_runs_the_challenge_race_and_keeps_the_garage_car() -> void:
	var date := _date_with_other_car()
	DailyChallenge.today_override = date
	var c := DailyChallenge.pick(date)
	var card: Screen = load(DailyChallenge.CARD_SCENE).instantiate()
	add_child(card)
	await get_tree().process_frame
	(card.find_child("Start", true, false) as Button).pressed.emit()
	assert_true(UiKit.last_navigation.contains("drive_test"), "Start launches the race")
	card.queue_free()
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await physics_frames(3)
	var s: MatchSession = d.get("session")
	assert_true(s.mode is RaceMode, "a race")
	assert_eq(str((s.arena as RaceTrack).track_def.id), str(c["track"]), "the challenge circuit")
	assert_eq(s.arena.theme_id, str(c["map"]), "on its venue")
	assert_eq((s.mode as RaceMode).laps_total(), int(c["laps"]), "the challenge laps")
	assert_eq(str(s.settings["bot_difficulty"]), str(c["bot_difficulty"]))
	assert_eq(RaceMode.weather_of(s.settings), str(c["weather"]))
	assert_eq(int(s.looks[s.local_kart_id]["car"]), int(c["car"]), "driving the challenge car")
	assert_eq(s.karts.size(), 1 + DailyChallenge.RULES.bots, "against bots")
	assert_eq(int(Prefs.get_value("profile", "car")), GARAGE_CAR, "the saved garage car is unchanged")
	assert_true(RaceMode.load_cup(s.settings) == null, "one race, not a cup")
	d.queue_free()

func test_finishing_records_the_best_time_and_results_show_it() -> void:
	# The shortest circuit and one lap keep this test quick; the challenge is otherwise today's.
	DailyChallenge.today_override = DATE
	var c := DailyChallenge.pick(DATE)
	c["track"] = "dune_sprint"
	c["map"] = "desert"
	c["laps"] = 1
	DailyChallenge.pending = c
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await physics_frames(3)
	var s: MatchSession = d.get("session")
	var driver := BotDriver.new(s.arena.get_waypoints(), 0)  # the player's kart, driven by InputFrames
	driver.combat = s.combat
	driver.kart_id = s.local_kart_id
	driver.apply_difficulty(BotDifficulty.get_def("hard"))
	s.input_source = func(tick: int) -> InputFrame: return driver.think(s.karts[s.local_kart_id], tick)
	var finishes := CombatHarness.count_events(s, "race_finish")
	var mine: Array = []
	var n := 0
	while mine.is_empty() and n < 60 * 150:
		await physics_frames(30)
		n += 30
		for f: Array in finishes:
			if int(f[0]) == s.local_kart_id:
				mine = f
	assert_false(mine.is_empty(), "the player's car finished")
	var best := DailyChallenge.best_on(DailyChallenge.load_state(), DATE)
	assert_near(best, float(mine[2]), 0.01, "the finish time is today's best")
	assert_eq(DailyChallenge.streak_on(DailyChallenge.load_state(), DATE), 1, "streak started")
	s.mode.host_end()  # don't wait for the rest of the field
	await physics_frames(3)
	var results := s.hud.results
	assert_true(results != null, "results shown")
	var text := _texts(results)
	assert_true(text.contains("Daily best"), text)
	assert_true(text.contains(RacePanel._clock(best)), "with the time")
	assert_true(text.contains("Gold"), "and the gold verdict")
	assert_eq(int(Prefs.get_value("profile", "car")), GARAGE_CAR, "garage car still unchanged")
	d.queue_free()

func test_a_rematch_reruns_the_same_challenge() -> void:
	DailyChallenge.today_override = DATE
	DailyChallenge.pending = DailyChallenge.pick(DATE)
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await physics_frames(3)
	assert_true(DailyChallenge.pending.is_empty(), "taken by the race")
	var s: MatchSession = d.get("session")
	s.hud.rematch_requested.emit()
	assert_eq(str(DailyChallenge.pending.get("date", "")), DATE, "Rematch runs the same challenge again")
	d.queue_free()
