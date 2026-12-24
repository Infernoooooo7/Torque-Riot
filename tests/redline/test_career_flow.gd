extends TestCase
## From the hub through a race to the rewards and on to the next one; the LAN lobby's Redline rules.

func before_each() -> void:
	RedlineCareerHarness.fresh()
	Prefs.set_value("profile", "howto_seen", 99)
	Prefs.set_value("profile", "practice_mode", Redline.MODE)

func after_each() -> void:
	if Net.state != Net.State.OFFLINE:
		Net.leave("")
	Net.settings = Net.DEFAULT_SETTINGS.duplicate()
	RedlineCareerHarness.restore()
	Prefs.set_value("profile", "howto_seen", 0)
	Prefs.set_value("profile", "practice_mode", "scrap_brawl")

## drive_test with a career event, the local player reported as finishing in `place`.
func _race(place: int) -> Node:
	Redline.pending = RedlineCareer.event_race(RedlineCareer.DEF.events[0], RedlineProfile.player_look(), 11)
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await physics_frames(3)
	var s: MatchSession = d.get("session")
	var order: Array = s.karts.keys()
	order.erase(s.local_kart_id)
	order.insert(place - 1, s.local_kart_id)
	for i in order.size():
		s.emit_event("race_finish", [order[i], i + 1, 60.0 + i])
	s.mode.host_end()
	await physics_frames(2)
	return d

## The HUD may show its own finish card first; the rewards follow it.
func _rewards(d: Node) -> RedlineRewardsScreen:
	var hud: Hud = d.get("session").hud
	if hud.results == null and hud.get("card") != null:
		(hud.get("card") as Object).emit_signal("closed")
		await get_tree().process_frame
	return hud.results as RedlineRewardsScreen

func test_a_race_pays_once_and_offers_the_next_event() -> void:
	var d := await _race(1)
	var s: MatchSession = d.get("session")
	assert_eq(s.karts.size(), 1 + RedlineCareer.DEF.events[0].bots)
	var r: RedlineRewardsScreen = await _rewards(d)
	assert_true(r != null, "the rewards open after a REDLINE race")
	assert_eq(r.receipt["place"], 1)
	var earned := RedlineProfile.credits - RedlineRewards.ECONOMY.start_credits
	assert_gt(earned, RedlineCareer.DEF.events[0].prize, "the prize and the first win")
	assert_eq(r.receipt["total"], earned)
	RedlineRaceFlow.pay(s)
	assert_eq(RedlineProfile.credits - RedlineRewards.ECONOMY.start_credits, earned, "paid once")
	assert_true(RedlineCareerHarness.press(r, "Next"), "the next event is offered")
	assert_eq(str(Redline.pending.get("event", "")), "c1_2")
	assert_true(Redline.pending.has("redline_field"), "with its own rivals")
	d.queue_free()
	await get_tree().process_frame
	assert_eq(RedlineProfile.credits - RedlineRewards.ECONOMY.start_credits, earned, "leaving does not pay again")

func test_race_again_uses_the_car_as_it_is_now() -> void:
	var d := await _race(4)
	RedlineProfile.save().data["credits"] = 5000
	RedlineProfile.upgrade("brisk_rs", "engine")
	var r: RedlineRewardsScreen = await _rewards(d)
	assert_true(RedlineCareerHarness.button(r, "Next") == null, "4th does not open the next event")
	assert_true(RedlineCareerHarness.press(r, "Again"))
	assert_eq(str(Redline.pending["event"]), "c1_1")
	assert_eq(int(Redline.pending["player_look"]["levels"]["engine"]), 1)
	d.queue_free()

func test_upgrade_goes_to_the_hub_page() -> void:
	var d := await _race(2)
	var r: RedlineRewardsScreen = await _rewards(d)
	RedlineCareerHarness.press(r, "Upgrade")
	assert_eq(RedlineHub.open_tab, "upgrades")
	d.queue_free()

func test_leaving_before_the_rewards_still_pays() -> void:
	var d := await _race(1)
	(d.get("session") as MatchSession).remove_meta(RedlineRaceFlow.RECEIPT)
	RedlineCareerHarness.fresh()  # as if nothing had been paid yet
	d.queue_free()
	await physics_frames(2)
	assert_gt(RedlineProfile.credits, RedlineRewards.ECONOMY.start_credits)

func test_rewards_screen_from_a_plain_receipt() -> void:
	var r := (load("res://src/redline/ui/rewards.tscn") as PackedScene).instantiate() as RedlineRewardsScreen
	r.receipt = {"event": "c1_1", "place": 1, "finished": true, "time": 75.25, "best_lap": 36.1, "top_speed": 216.0, "lines": [["1st place", 2400], ["Clean race", 240]],
		"total": 2640, "credits_before": 0, "credits_after": 2640, "stars": 3, "new_stars": 2, "next_event": "c1_2", "opened_event": true}
	add_child(r)
	await get_tree().process_frame
	var t := RedlineCareerHarness.texts(r)
	for want: String in ["First Lights", "1st", "1:15.2", "216 km/h", "+2,400", "Clean race", "Win the race", "New event open: Sea Breeze"]:
		assert_true(t.contains(want), want + " in\n" + t)
	assert_eq((r.find_child("Star_0", true, false).get_child(0) as RedlineGlyph).value, 1)
	assert_eq((r.find_child("Star_2", true, false).get_child(0) as RedlineGlyph).value, 0)
	assert_true(r.find_child("Star_1", true, false).find_child("New", true, false) != null, "a new star is marked")
	r._tween.custom_step(60.0)
	assert_eq((r.find_child("Total", true, false) as Label).text, "+2,640", "counted up")
	r.queue_free()

func test_the_result_reads_the_mode_and_the_hud() -> void:
	var d := await _race(2)
	var s: MatchSession = d.get("session")
	var r := RedlineRaceFlow.result_of(s, {"drift_m": 321.0, "near_misses": 4})
	assert_eq([r["place"], r["finished"], r["event"], r["prize"]], [2, true, "c1_1", RedlineCareer.DEF.events[0].prize])
	assert_near(r["time"], 61.0, 0.01)
	if not s.mode.has_method(&"result_for"):
		assert_near(r["drift_m"], 321.0, 0.01)
	assert_eq(r["rating"], RedlineProfile.stats("brisk_rs").rating)
	d.queue_free()

func test_lobby_offers_redline_with_track_laps_and_equal_cars() -> void:
	assert_eq(Net.host(47861), OK)
	Net.settings["cup"] = "riot_cup"
	var lobby: Control = load("res://src/ui/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var mode := lobby.find_child("Mode", true, false) as OptionButton
	var equal := lobby.find_child("RedlineEqual", true, false) as CheckButton
	assert_false(equal.visible, "hidden in other modes")
	var idx := range(mode.item_count).filter(func(i: int) -> bool: return mode.get_item_text(i) == "Redline")
	assert_eq(idx.size(), 1, "Redline in the list")
	mode.item_selected.emit(idx[0])
	assert_eq(Net.settings["mode"], Redline.MODE)
	assert_true(equal.visible)
	assert_true(ResourceLoader.exists("res://data/redline/tracks/%s.tres" % Net.settings["track"]), "a REDLINE track")
	assert_eq(str(Net.settings["cup"]), "", "no kart Cup")
	var tracks := lobby.find_child("RedlineTrack", true, false) as OptionButton
	assert_eq(tracks.item_count, RedlineCareer.playable_tracks().size())
	equal.button_pressed = true
	assert_true(Net.settings["redline_equal"])
	var game := lobby.find_child("RedlineGame", true, false) as OptionButton  # 2.0.5
	assert_true(RedlineArcade.of(Net.settings) == null, "a race unless the host picks something else")
	var names := range(game.item_count).map(func(i: int) -> String: return game.get_item_text(i))
	assert_eq(names, ["Race", "Knockout", "Speed Trap", "Drift Attack", "Stunt Run", "Wreck Run", "Blue Lights"], "what several people can play")
	game.item_selected.emit(1)
	assert_eq(RedlineArcade.of(Net.settings).id, "knockout")
	assert_true((lobby.get("summary") as Label).text.contains("Knockout"), "guests read it too")
	assert_false((lobby.find_child("LapsRow", true, false) as Control).visible, "it has its own length")
	game.item_selected.emit(0)
	assert_true((lobby.find_child("LapsRow", true, false) as Control).visible)
	assert_true(RedlineArcade.of(Net.settings) == null)
	var race := range(mode.item_count).filter(func(i: int) -> bool: return mode.get_item_text(i) == "Race")
	mode.item_selected.emit(race[0])
	assert_false(ResourceLoader.exists("res://data/redline/tracks/%s.tres" % str(Net.settings.get("track", "-"))), "back to a kart circuit or cup")
	lobby.queue_free()

func _lan_match(extra: Dictionary) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	var settings := {"mode": Redline.MODE, "track": "proving_ground", "bots": 3, "seed": 9, "map": "harbor", "race_laps": 1}
	settings.merge(extra)
	var look := func(car: String, paint: String) -> Dictionary: return {RedlineCars.LOOK_KEY: {"car": car, "paint": paint, "levels": {}}}
	s.setup(true, settings, {1: {"name": "A", "look": look.call("brisk_rs", "ff0000")}, 2: {"name": "B", "look": look.call("solenne_w16", "00ff00")}})
	return s

func test_equal_cars_puts_everybody_in_the_same_car() -> void:
	var s := _lan_match({"redline_equal": true})
	var ratings := {}
	for id: int in s.karts:
		ratings[(s.karts[id] as RedlineCar).stats.rating] = true
	assert_eq(ratings.size(), 1, "players and rivals alike")
	assert_eq((s.karts[0] as RedlineCar).car_look["paint"], "ff0000", "their own paint")
	assert_eq((s.karts[1] as RedlineCar).car_look["paint"], "00ff00")
	s.queue_free()

func test_without_equal_cars_everybody_brings_their_own() -> void:
	var s := _lan_match({})
	assert_eq(str((s.karts[0] as RedlineCar).spec.id), "brisk_rs")
	assert_eq(str((s.karts[1] as RedlineCar).spec.id), "solenne_w16")
	var avg := ((s.karts[0] as RedlineCar).stats.rating + (s.karts[1] as RedlineCar).stats.rating) / 2.0
	for id in range(2, 5):
		assert_near((s.karts[id] as RedlineCar).stats.rating, avg, avg * 0.12, "rivals between the two players")
	s.queue_free()
