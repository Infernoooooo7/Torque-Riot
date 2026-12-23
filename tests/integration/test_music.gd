extends TestCase
## 2.2 (owner: "remove the beep and unnecessary sounds … replace them with non copyrighted music, add a
## lot so it's random at each map and each game mode and also in the main menu").

const LIB: MusicLibrary = MusicPlayer.LIBRARY
const LOAD_MS := 5000  ## real time for a track to load or run out

func after_each() -> void:
	Audio.music.stop()

func test_there_is_a_lot_of_it_and_all_of_it_is_ours() -> void:
	assert_gt(float(LIB.titles.size()), 20.0, "tracks")
	var used := {}
	for p: String in ["menu_riot", "menu_redline", "battle", "race", "time_trial", "redline"]:
		assert_gt(float((LIB.pools[p] as Array).size()), 5.0, "%s has a choice" % p)
		for id: String in LIB.pools[p]:
			used[id] = true
	for id: String in LIB.titles:
		assert_true(used.has(id), "%s is played somewhere" % id)
		var s := load(MusicLibrary.DIR + id + ".ogg") as AudioStream
		assert_true(s != null and s.get_length() > 80.0, "%s is a whole track" % id)
	var ledger := FileAccess.get_file_as_string("res://assets/licenses.json")
	assert_true(ledger.contains("assets/music/"), "in the licence ledger")

func test_a_random_track_that_was_not_just_heard() -> void:
	var last: Array[String] = []
	var seen := {}
	for i in 60:
		var id := Audio.music.draw("battle")
		assert_false(last.has(id), "%s again too soon" % id)
		seen[id] = true
		last.append(id)
		if last.size() > LIB.remember:
			last.pop_front()
	assert_eq(seen.size(), (LIB.pools["battle"] as Array).size(), "every track gets its turn")

func test_every_mode_has_its_own_pool() -> void:
	for c: Array in [[{"mode": "scrap_brawl"}, "battle"], [{"mode": "bolt_rush"}, "battle"], [{"mode": "race"}, "race"],
			[{"mode": "race", "time_trial": true}, "time_trial"], [{"mode": Redline.MODE}, "redline"]]:
		Audio.match_music(c[0])
		assert_eq(Audio.music.pool, c[1], str(c[0]))
		assert_true((LIB.pools[c[1]] as Array).has(Audio.music.track), "%s from its pool" % Audio.music.track)

func test_menu_pages_keep_the_track_and_a_rematch_brings_a_new_one() -> void:
	Audio.menu_music(true, "menu_riot")
	var first := Audio.music.track
	Audio.menu_music(true, "menu_riot")
	assert_eq(Audio.music.track, first, "the next page plays on")
	Audio.menu_music(true, "menu_redline")
	assert_ne(Audio.music.track, first, "REDLINE's garage has its own")
	Audio.match_music({"mode": "race"})
	var race := Audio.music.track
	Audio.match_music({"mode": "race"})
	assert_ne(Audio.music.track, race, "a rematch sounds different")

func test_it_plays_and_goes_on_to_the_next_track() -> void:
	Audio.match_music({"mode": "scrap_brawl"})
	var first := Audio.music.track
	await _until(Audio.music.playing)
	assert_true(Audio.music.playing(), "playing")
	var deck: AudioStreamPlayer = Audio.music._players[Audio.music._now]
	deck.seek(deck.stream.get_length() - LIB.fade_s * 0.5)
	await _until(func() -> bool: return Audio.music.track != first and Audio.music.playing())
	assert_ne(Audio.music.track, first, "the next one")
	Audio.set_round_time_left(0.0)
	assert_near(deck.pitch_scale, 1.0 + LIB.push_pitch, 0.001, "the last seconds press on")
	Audio.calm_music()
	assert_near(deck.pitch_scale, 1.0, 0.001)
	assert_true(Audio.music.playing(), "plays on under the results")

func test_a_hitch_at_the_end_does_not_silence_it() -> void:
	Audio.match_music({"mode": "scrap_brawl"})
	var first := Audio.music.track
	await _until(Audio.music.playing)
	(Audio.music._players[Audio.music._now] as AudioStreamPlayer).stop()  # it ran out while the phone was busy
	await _until(func() -> bool: return Audio.music.track != first and Audio.music.playing())
	assert_ne(Audio.music.track, first, "the next one")
	assert_true(Audio.music.playing(), "and it plays")

func test_no_more_beeps() -> void:
	for n: String in ["beep", "pickup"]:
		assert_false(SfxSynth.NAMES.has(n), "%s is gone" % n)
	var s := CombatHarness.session(self)
	var hud := s.create_presentation(false)
	Audio.last_sfx = ""
	s.shifts.announced.emit("wind", 5.0)
	assert_eq(Audio.last_sfx, "", "an announcement is read, not honked")
	hud.crosshair._hit_marker(s.local_kart_id if s.local_kart_id != -1 else 0, false)
	assert_eq(Audio.last_sfx, "", "the hit marker is seen, not heard")
	var page := (load("res://src/ui/credits.tscn") as PackedScene).instantiate() as Screen
	add_child(page)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(Audio.last_sfx, "", "opening a page makes no sound of its own")
	page.queue_free()
	s.queue_free()

func _until(done: Callable) -> void:
	var t0 := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - t0 < LOAD_MS:
		await get_tree().process_frame
