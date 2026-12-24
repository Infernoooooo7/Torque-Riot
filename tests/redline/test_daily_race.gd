extends TestCase
## REDLINE's daily race (2.11): the date alone picks it, the car is lent, and the first top-three finish
## of a day pays a bonus that grows with every day in a row.

const DAY := "2027-03-10"

var hub: RedlineHub

func before_each() -> void:
	RedlineCareerHarness.fresh()
	DailyChallenge.today_override = DAY

func after_each() -> void:
	if is_instance_valid(hub):
		hub.queue_free()
	DailyChallenge.today_override = ""
	Redline.pending = {}
	RedlineHub.open_tab = RedlineHub.HOME
	RedlineCareerHarness.restore()

func _date(day: int) -> String:
	return Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_datetime_string(DAY)) + day * 86400)

func _finish(date: String, place: int, finished: bool = true) -> Dictionary:
	return RedlineProfile.award({"event": "", "place": place, "finished": finished, "prize": 1000, "daily": date})

func test_the_date_alone_picks_it() -> void:
	assert_eq(RedlineDaily.pick(DAY), RedlineDaily.pick(DAY))
	var seen := {}
	for i in 60:
		var d := RedlineDaily.pick(_date(i))
		for key: String in ["track", "car", "weather", "time", "traffic", "difficulty", "laps"]:
			if not seen.has(key):
				seen[key] = {}
			seen[key][d[key]] = true
		assert_true(RedlineCareer.has_track(d["track"]), d["track"])
		assert_eq(str(RedlineCars.car(d["car"]).id), str(d["car"]))
		assert_true(RaceMode.WEATHERS.has(d["weather"]) and RedlineTime.ids().has(d["time"]) and RedlineCivilians.RULES.amounts.has(d["traffic"]))
	for key: String in seen:
		assert_true((seen[key] as Dictionary).size() > 1, "%s changes from day to day" % key)
	assert_true((seen["track"] as Dictionary).size() >= RedlineCareer.playable_tracks().size() - 1, "all the tracks get their turn")

func test_the_race_is_the_same_for_everybody_in_a_lent_car() -> void:
	var d := RedlineDaily.pick(DAY)
	var race := RedlineDaily.race(DAY)
	RedlineCareerHarness.give(1_000_000)
	RedlineProfile.upgrade("brisk_rs", "engine")
	assert_eq(RedlineDaily.race(DAY), race, "whatever you own")
	assert_eq(race["player_look"]["car"], d["car"])
	assert_eq(race["track"], d["track"])
	assert_eq((race["redline_field"] as Array).size(), int(race["bots"]))
	assert_eq(RedlineRaceFlow.again(race), race, "and the same again after a retry")

func test_the_bonus_is_paid_once_a_day_for_the_top_three() -> void:
	var before := RedlineProfile.credits
	var r := _finish(DAY, 4)
	assert_eq(RedlineProfile.credits - before, 450, "fourth: the race's own prize only")
	assert_false(RedlineDaily.collected(DAY))
	_finish(DAY, 1, false)
	assert_false(RedlineDaily.collected(DAY), "not finished is not a finish")
	before = RedlineProfile.credits
	r = _finish(DAY, 3)
	assert_eq(RedlineProfile.credits - before, 600 + RedlineDaily.bonus(1))
	assert_eq(r["daily"], DAY)
	assert_true(RedlineDaily.collected(DAY))
	before = RedlineProfile.credits
	_finish(DAY, 1)
	assert_eq(RedlineProfile.credits - before, 1000, "once a day")
	RedlineCareerHarness.reopen()
	assert_true(RedlineDaily.collected(DAY), "kept after a restart")

func test_days_in_a_row_pay_more_until_a_day_is_missed() -> void:
	for i in RedlineDaily.RULES.streak_max + 2:
		var before := RedlineProfile.credits
		_finish(_date(i), 1)
		assert_eq(RedlineProfile.credits - before, 1000 + RedlineDaily.bonus(i + 1))
		assert_eq(RedlineDaily.streak(_date(i)), i + 1)
	var last := RedlineDaily.RULES.streak_max + 1
	assert_eq(RedlineDaily.bonus(last + 5), RedlineDaily.bonus(RedlineDaily.RULES.streak_max), "it stops growing")
	assert_true(RedlineDaily.bonus(2) > RedlineDaily.bonus(1))
	assert_eq(RedlineDaily.streak(_date(last + 1)), last + 1, "still alive the next day")
	assert_eq(RedlineDaily.streak(_date(last + 2)), 0, "gone after a day without")
	var before := RedlineProfile.credits
	_finish(_date(last - 1), 1)
	assert_eq(RedlineProfile.credits - before, 1000, "a clock turned back pays nothing again")
	assert_eq(RedlineDaily.streak(_date(last)), last + 1, "and breaks nothing")

func test_junk_in_the_save_is_dropped() -> void:
	for junk: Variant in [5, [], {"last": 7}, {"last": "yesterday", "streak": 3}, {"last": "2027-13-45", "streak": 3}, {"last": "2027-02-30", "streak": 3}, {"last": DAY, "streak": -4}, {"last": DAY, "streak": INF}]:
		var d: Dictionary = RedlineSave.clean({"daily": junk})["daily"]
		assert_true(d.is_empty() or int(d["streak"]) >= 1, str(junk))
	assert_true(RedlineDaily.is_date("2028-02-29") and not RedlineDaily.is_date("2027-02-29"))
	assert_eq(RedlineSave.clean({"daily": {"last": DAY, "streak": 3.0}})["daily"], {"last": DAY, "streak": 3})

func test_from_the_home_page_to_the_race() -> void:
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1426, 648)]:
		var vp := SubViewport.new()
		vp.size = size
		add_child(vp)
		RedlineHub.open_tab = RedlineHub.HOME
		hub = (load(RedlineHub.SCENE) as PackedScene).instantiate()
		vp.add_child(hub)
		await get_tree().process_frame
		await get_tree().process_frame
		var tile := hub.find_child("Go_Daily", true, false) as PictureTile
		assert_true(tile != null, "a tile on the home page")
		for t: PictureTile in hub.find_child("Places", true, false).get_children():
			for l: Label in [t.title, t.note]:
				var font := l.get_theme_font("font")
				for word in l.text.split(" "):
					assert_true(font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x <= l.size.x, "%s: '%s' is cut" % [size, word])
				assert_eq(l.get_visible_line_count(), l.get_line_count(), "%s: '%s' has hidden lines" % [size, l.text])
			assert_true(t.get_global_rect().encloses(t.title.get_global_rect()), "%s: '%s' inside its tile" % [size, t.title.text])
		assert_true(RedlineCareerHarness.press(hub, "Go_Daily"))
		await get_tree().process_frame
		await get_tree().process_frame
		assert_eq(hub.tab_id, "daily")
		var d := RedlineDaily.pick(DAY)
		var texts := RedlineCareerHarness.texts(hub)
		assert_true(texts.contains(RedlineCareer.track_for(d["track"]).display_name), texts)
		assert_true(texts.contains(RedlineCars.car(d["car"]).display_name), "the lent car is named")
		assert_true(texts.contains(RedlineRewards.money(RedlineDaily.bonus(1))), "and the bonus")
		for c: Control in UiKit.focusables(hub):
			assert_true(Rect2(Vector2.ZERO, size).encloses(c.get_global_rect()), "%s on the screen" % c.name)
		assert_true(RedlineCareerHarness.press(hub, "Race"))
		assert_eq(Redline.pending[RedlineDaily.KEY], DAY)
		assert_eq(UiKit.last_navigation, RedlineHub.RACE)
		vp.queue_free()
		await get_tree().process_frame

func test_a_whole_race_in_the_lent_car_pays_the_bonus() -> void:
	Prefs.set_value("profile", "howto_seen", 99)
	Prefs.set_value("profile", "practice_mode", Redline.MODE)
	Redline.pending = RedlineDaily.race(DAY)
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await physics_frames(3)
	var s: MatchSession = d.get("session")
	assert_eq(str((s.karts[s.local_kart_id] as RedlineCar).spec.id), RedlineDaily.pick(DAY)["car"], "you drive the lent car")
	assert_eq(s.karts.size(), 1 + RedlineDaily.RULES.rivals)
	var order: Array = s.karts.keys()
	order.erase(s.local_kart_id)
	order.insert(1, s.local_kart_id)
	for i in order.size():
		s.emit_event("race_finish", [order[i], i + 1, 60.0 + i])
	s.mode.host_end()
	await physics_frames(2)
	if s.hud.results == null and s.hud.get("card") != null:
		(s.hud.get("card") as Object).emit_signal("closed")
		await get_tree().process_frame
	var r := s.hud.results as RedlineRewardsScreen
	assert_true(r != null, "the rewards open")
	var texts := RedlineCareerHarness.texts(r)
	assert_true(texts.contains("Daily Race") and texts.contains("Daily bonus, day 1"), texts)
	assert_true(RedlineDaily.collected(DAY))
	assert_eq(RedlineProfile.owned.size(), 1, "the car was only lent")
	assert_true(RedlineCareerHarness.press(r, "Hub"))
	assert_eq(RedlineHub.open_tab, "daily")
	d.queue_free()
	await get_tree().process_frame
	Prefs.set_value("profile", "howto_seen", 0)
	Prefs.set_value("profile", "practice_mode", "scrap_brawl")
