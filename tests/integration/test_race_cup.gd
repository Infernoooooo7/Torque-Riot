extends TestCase
## Race R2 (0.12.1): four circuits and the Riot Cup — each race on its own venue, points carried
## across races (by driver name), Next race from the results, a final Cup table.

const CUP := "res://data/cups/riot_cup.tres"

func _init() -> void:
	timeout_s = 900.0

func after_each() -> void:
	RaceMode.practice_next = {}

func test_every_track_is_sound() -> void:
	for f: String in DirAccess.get_files_at("res://data/tracks"):
		if not f.ends_with(".tres"):
			continue
		var def: TrackDef = load("res://data/tracks/" + f)
		var path := TrackPath.new(def)
		assert_true(path.length > 550.0 and path.length < 850.0, "%s lap %.0f m" % [def.id, path.length])
		var tightest := INF
		for i in path.count():
			tightest = minf(tightest, path.radius_at(i))
		assert_gt(tightest, 7.0, "%s tightest bend %.1f m" % [def.id, tightest])
		# No two parts of the road closer than a road width plus barriers (non-adjacent stretches).
		var gap := INF
		for i in range(0, path.count(), 3):
			for j in range(i + 1, path.count(), 3):
				var along := absf(path.dists[i] - path.dists[j])
				along = minf(along, path.length - along)
				if along > def.road_width * 4.0:
					gap = minf(gap, path.positions[i].distance_to(path.positions[j]))
		assert_gt(gap, def.road_width + 6.0, "%s sections %.1f m apart" % [def.id, gap])
		var half := def.floor_tiles * def.floor_tile_size * 0.5
		for p: Vector3 in path.positions:
			assert_lt(maxf(absf(p.x), absf(p.z)), half - def.road_width, "%s inside its floor" % def.id)

func test_a_bot_laps_every_cup_track() -> void:
	var cup: CupDef = load(CUP)
	for i in cup.race_count():
		var s := CombatHarness.session(self, {"mode": "race", "race_laps": 1, "bots": 1, "cup": "riot_cup", "cup_round": i})
		var t := s.arena as RaceTrack
		assert_eq(str(t.track_def.id), cup.tracks[i], "race %d circuit" % i)
		assert_eq(t.theme.id, cup.maps[i], "race %d venue" % i)
		var fin := CombatHarness.count_events(s, "race_finish")
		var n := 0
		while fin.is_empty() and n < 60 * 90:
			await physics_frames(30)
			n += 30
		assert_eq(fin.size(), 1, "%s: a bot finished a lap (%.0f s)" % [cup.tracks[i], n / 60.0])
		s.queue_free()
		await physics_frames(2)

func test_cup_points_carry_and_the_cup_restarts_after_the_last_race() -> void:
	var st := {"mode": "race", "cup": "riot_cup", "cup_round": 0, "cup_points": {}}
	var race1 := [[3, "Ana", 10], [5, "Bo", 8], [1, "Cy", 6]]
	var after1 := RaceMode.after_race(st, race1)
	assert_eq(int(after1["cup_round"]), 1)
	assert_eq(int(after1["cup_points"]["Ana"]), 10)
	var race2 := [[0, "Bo", 10], [2, "Cy", 8], [7, "Ana", 6]]
	var after2 := RaceMode.after_race(after1, race2)
	assert_eq(int(after2["cup_points"]["Bo"]), 18)
	assert_eq(int(after2["cup_points"]["Ana"]), 16)
	var rows := RaceMode.cup_rows(after1, race2)
	assert_eq(rows[0][0], "Bo", "cup table sorted by total (18)")
	assert_eq(int(rows[0][1]), 18)
	var last := {"mode": "race", "cup": "riot_cup", "cup_round": 3, "cup_points": {"Ana": 30}}
	assert_true(RaceMode.is_last_cup_race(last))
	var again := RaceMode.after_race(last, race1)
	assert_eq(int(again["cup_round"]), 0, "a new cup starts")
	assert_true((again["cup_points"] as Dictionary).is_empty())
	var single := {"mode": "race", "track": "dune_sprint"}
	assert_eq(RaceMode.after_race(single, race1), single, "single races rematch as they were")

func test_results_show_the_cup_table_and_next_race() -> void:
	var r: Screen = load("res://src/ui/results_screen.tscn").instantiate()
	r.set("standings", [[0, "Ana", 10], [1, "Bo", 8]])
	r.set("can_rematch", true)
	r.set("cup_title", "Riot Cup — race 2 of 4")
	r.set("cup_rows", [["Ana", 18], ["Bo", 16]])
	add_child(r)
	await get_tree().process_frame
	assert_true(r.find_child("CupTable", true, false) != null, "cup table")
	assert_eq((r.find_child("Rematch", true, false) as Button).text, "Next race")
	r.queue_free()

func test_practice_race_is_the_cup_and_next_race_follows_on() -> void:
	Prefs.set_value("profile", "practice_mode", "race")
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await physics_frames(2)
	var s: MatchSession = d.get("session")
	assert_eq(str(s.settings.get("cup", "")), "riot_cup", "practice race runs the cup")
	assert_eq(int(s.settings.get("cup_round", -1)), 0)
	RaceMode.practice_next = RaceMode.after_race(s.settings, [[0, "Driver", 10]])
	d.queue_free()
	await physics_frames(2)
	var d2: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d2)
	await physics_frames(2)
	var s2: MatchSession = d2.get("session")
	assert_eq(int(s2.settings.get("cup_round", -1)), 1, "next race of the cup")
	assert_eq(str((s2.arena as RaceTrack).track_def.id), "canopy_run")
	d2.queue_free()
	Prefs.set_value("profile", "practice_mode", "scrap_brawl")
