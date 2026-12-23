extends TestCase
## 1.0.6: race weather. A race's weather is chosen in the lobby / Practice: Changing (the random
## shifts, as before), Clear (none), Storm (the map's own storm — rain, sandstorm, blizzard — the whole
## race: wet road, less grip) or Fog (the whole race). It travels in the match settings, so every LAN
## peer applies the same weather from the start.

func _init() -> void:
	timeout_s = 300.0

func after_each() -> void:
	if Net.state != Net.State.OFFLINE:
		Net.leave("")
	Net.settings = {"mode": "scrap_brawl", "bots": 0, "bot_takeover": false}
	Prefs.set_value("profile", "race_weather", "changing")
	Prefs.set_value("profile", "practice_mode", "scrap_brawl")

func _race(weather: String) -> MatchSession:
	var x := {"mode": "race", "race_laps": 3}
	if weather != "":
		x["weather"] = weather
	return CombatHarness.session(self, x)

func test_weather_choices() -> void:
	assert_eq(RaceMode.WEATHERS, ["changing", "clear", "storm", "fog"] as Array[String])
	assert_eq(RaceMode.WEATHER_NAMES.size(), RaceMode.WEATHERS.size())
	assert_eq(RaceMode.weather_of({}), "changing", "default: as before")
	assert_eq(RaceMode.weather_of({"weather": "nonsense"}), "changing", "unknown: as before")
	assert_eq(RaceMode.weather_of({"weather": "storm"}), "storm")

func test_storm_lasts_the_whole_race() -> void:
	var s := _race("storm")
	await physics_frames(2)
	assert_true(s.shifts.enabled.is_empty(), "no random shifts on top")
	assert_true(s.arena.is_raining(), "storm from the start")
	assert_gt(s.arena.wetness, 0.5, "wet road")
	assert_lt(s.combat.env_grip_mult, 1.0, "less grip")
	await physics_frames(240)
	assert_true(s.arena.is_raining(), "still storming")
	s.queue_free()

func test_clear_fog_and_changing() -> void:
	var clear := _race("clear")
	await physics_frames(2)
	assert_true(clear.shifts.enabled.is_empty(), "clear: no shifts")
	assert_false(clear.arena.is_raining())
	assert_near(clear.combat.env_grip_mult, 1.0, 0.001)
	var base_fog := clear.arena.fog_density()
	clear.queue_free()
	var fog := _race("fog")
	await physics_frames(2)
	assert_true(fog.shifts.enabled.is_empty(), "fog: no shifts")
	assert_gt(fog.arena.fog_density(), base_fog * 2.0, "fog the whole race")
	assert_false(fog.arena.is_raining())
	fog.queue_free()
	var changing := _race("")
	await physics_frames(2)
	assert_false(changing.shifts.enabled.is_empty(), "changing: the random shifts, as before")
	changing.queue_free()

func test_weather_in_lobby_and_practice() -> void:
	assert_eq(Net.host(47836), OK)
	Net.set_setting("mode", "race")
	var lobby: Control = load("res://src/ui/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var opt := lobby.find_child("RaceWeather", true, false) as OptionButton
	assert_true(opt != null, "lobby: race weather")
	opt.item_selected.emit(2)
	assert_eq(str(Net.settings["weather"]), "storm")
	lobby.queue_free()
	var m: Control = load("res://src/ui/main_menu.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	(m.find_child("Race", true, false) as Button).pressed.emit()
	var popt := m.find_child("PracticeWeather", true, false) as Picker
	assert_true(popt != null, "menu: practice race weather")
	popt.item_selected.emit(3)
	assert_eq(str(Prefs.get_value("profile", "race_weather")), "fog")
	m.queue_free()
	Prefs.set_value("profile", "practice_mode", "race")
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await physics_frames(2)
	var s: MatchSession = d.get("session")
	assert_eq(str(s.settings.get("weather", "")), "fog", "practice races use it")
	d.queue_free()

## 2.2: "the fog mode there's not much of a difference". A foggy race is one you can see is foggy.
func test_fog_hides_the_road_ahead_and_storms_close_in() -> void:
	for mode: String in ["race", "redline"]:
		var x := {"mode": mode, "race_laps": 1, "weather": "fog"}
		if mode == "redline":
			x["track"] = "costa_alta"
		var fog := CombatHarness.session(self, x)
		await physics_frames(2)
		assert_true(fog.arena.is_foggy())
		var sight := 200.0 if mode == "redline" else 110.0
		assert_lt(exp(-sight * fog.arena.fog_density()), 0.06, "%s: at %d m a car has all but gone" % [mode, sight])
		assert_gt(exp(-30.0 * fog.arena.fog_density()), 0.35, "%s: a car 30 m ahead is there to be raced" % mode)
		assert_gt(fog.arena._env.fog_sky_affect, 0.9, "the sky is gone")
		assert_lt(fog.arena._moon.light_energy, fog.arena._moon_energy * 0.5, "the sun is a pale patch")
		fog.queue_free()
		x["weather"] = "storm"
		var storm := CombatHarness.session(self, x)
		await physics_frames(2)
		assert_gt(storm.arena.fog_density(), storm.arena._base_fog, "rain hides the distance")
		storm.queue_free()

func test_air_is_dressed_in_fog_and_storm_and_clears() -> void:
	GreyboxArena.force_dressing = true
	var s := CombatHarness.session(self, {"mode": "scrap_brawl"})
	await physics_frames(2)
	var air := s.arena.air
	assert_true(air != null, "an arena with scenery has air")
	air.set_detail(true)
	s.arena.set_fog_bank(48.0)
	assert_true(air.veil.visible, "banks drift past")
	s.arena.set_fog_bank(0.0)
	assert_false(air.veil.visible)
	s.arena.set_rain(true, 1.0)
	assert_true(air.lens.visible, "drops on the lens")
	air._next = 0.0
	air._process(0.01)
	var ambient := s.arena._env.ambient_light_energy
	assert_gt(air.flash, 0.1, "lightning")
	air._again = 0.0
	for i in 120:
		air._strikes(1.0 / 60.0)
	assert_lt(s.arena._env.ambient_light_energy, ambient, "a flash passes")
	s.arena.set_rain(false, 0.0)
	assert_false(air.lens.visible)
	GreyboxArena.force_dressing = false
	s.queue_free()
