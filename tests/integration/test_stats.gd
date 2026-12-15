extends TestCase
## 0.13.2: player stats and achievements (this device). Counted from match events seen by the local
## player; an achievement unlocks when its stat reaches the threshold and is called out once.

func before_each() -> void:
	Prefs.set_value("profile", "stats", {})

func after_each() -> void:
	Prefs.set_value("profile", "stats", {})

func _local_session(extra: Dictionary = {}) -> MatchSession:
	var s := CombatHarness.session(self, extra)
	var t := s.arena
	s.host_add_kart(1, "Me", t.get_spawn_points()[0], t.spawn_heading(0))
	CombatHarness.script_local_input(s)
	return s

func test_achievement_data() -> void:
	var list := PlayerStats.achievements()
	assert_gt(list.size(), 9)
	var ids := {}
	for a: Dictionary in list:
		assert_true(a.has("id") and a.has("name") and a.has("desc") and a.has("stat") and a.has("goal"))
		assert_false(ids.has(a["id"]), "unique " + str(a["id"]))
		ids[a["id"]] = true
		assert_true(PlayerStats.STATS.has(a["stat"]), "%s counts a known stat" % a["id"])

func test_smashes_and_first_blood() -> void:
	var s := _local_session()
	var hud := s.create_presentation(false)
	var me := s.local_kart_id
	var rival := CombatHarness.kart(s, Vector3(0, 0, -10), 0.0, "Rival")
	await physics_frames(2)
	s.emit_event("smash", [rival, me])
	await physics_frames(2)
	assert_eq(PlayerStats.get_stat("smashes"), 1)
	assert_true(PlayerStats.unlocked("first_blood"))
	assert_true(hud.popup.text.contains("First Blood"), hud.popup.text)
	s.emit_event("smash", [me, rival])
	await physics_frames(2)
	assert_eq(PlayerStats.get_stat("smashes"), 1, "being smashed doesn't count")
	s.queue_free()

func test_race_win_podium_laps_and_mythic() -> void:
	var s := _local_session({"mode": "race", "race_laps": 1})
	s.create_presentation(false)
	var me := s.local_kart_id
	await physics_frames(2)
	s.emit_event("race_lap", [me, 1, 44.0])
	s.emit_event("crate_taken", [-1, me, &"gun_rocket"])
	s.emit_event("round_end", [[[me, "Me", 10], [9, "Bot", 8]], {}])
	await physics_frames(2)
	assert_eq(PlayerStats.get_stat("laps"), 1)
	assert_eq(PlayerStats.get_stat("races"), 1)
	assert_eq(PlayerStats.get_stat("race_wins"), 1)
	assert_eq(PlayerStats.get_stat("podiums"), 1)
	assert_eq(PlayerStats.get_stat("mythic_guns"), 1)
	assert_true(PlayerStats.unlocked("chequered_flag"))
	assert_true(PlayerStats.unlocked("mythic_find"))
	s.queue_free()

func test_stats_screen_lists_progress() -> void:
	PlayerStats.add("smashes", 12)
	var sc: Screen = load("res://src/ui/stats_screen.tscn").instantiate()
	add_child(sc)
	await get_tree().process_frame
	var text := ""
	for l: Label in sc.find_children("*", "Label", true, false):
		text += l.text + "\n"
	assert_true(text.contains("First Blood"), "achievements listed")
	assert_true(text.contains("12/50"), "progress towards Wrecking Crew")
	sc.queue_free()
	var p: Screen = load("res://src/ui/profile.tscn").instantiate()
	add_child(p)
	await get_tree().process_frame
	assert_true(p.find_child("Stats", true, false) is Button, "Profile opens Stats")
	p.queue_free()
