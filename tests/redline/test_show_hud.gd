extends TestCase
## REDLINE-SHOW-HUD: the numbers on screen are the race's numbers, nothing overlaps, the finish card and
## the results follow each other.

func _session(extra: Dictionary = {}) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	var settings := {"mode": Redline.MODE, "track": "proving_ground", "bots": 3, "seed": 7, "map": "harbor", "race_laps": 2}
	settings.merge(extra, true)
	s.setup(true, settings, {1: {"name": "Tester"}})
	return s

func _hud(s: MatchSession, with_touch: bool = false) -> RedlineHud:
	return s.create_presentation(with_touch) as RedlineHud

func test_no_kart_battle_pieces() -> void:
	var s := _session()
	var h := _hud(s, true)
	assert_true(h.crosshair == null and h.health_bar == null and h.threats == null and h.race_panel == null, "no hull, no crosshair")
	assert_true(h.touch is RedlineTouch, "REDLINE's thumbs")
	assert_true(h.minimap is RedlineMinimap)
	s.queue_free()

func test_numbers_come_from_the_race() -> void:
	var s := _session()
	var h := _hud(s)
	var car := s.karts[0] as RedlineCar
	var race := s.mode as RaceMode
	s.set_physics_process(false)
	s.on_event("race_go", [])
	s.on_event("race_pos", [2, 0, 1, 3])
	race._states[0]["laps"] = 1
	race._states[0]["started"] = true
	race._states[0]["lap_start"] = 10.0
	race.race_time = 73.46
	car.ball.linear_velocity = car.forward_dir() * 50.0
	car.gear = 4
	car.rpm = 0.6
	car.nitro = 0.42
	h._process(0.016)
	assert_eq(h.place_label.text, "2", "place")
	assert_eq(h.total_label.text, "/4")
	assert_eq(h.lap_label.text, "LAP 2/2")
	assert_eq(h.clock_label.text, "1:03.4", "this lap's clock")
	assert_eq(h.speed_label.text, "180", "50 m/s is 180 km/h")
	assert_eq(h.gear_label.text, "4")
	assert_near(float((h.rev_gauge.material as ShaderMaterial).get_shader_parameter("fill")), 0.6, 0.001, "revs")
	assert_near(h.nitro_bar.value, 0.42, 0.001, "nitro tank")
	assert_true(h.ahead_label.text.begins_with(str(s.names[2]).left(RacePanel.TOWER_NAME)), "who is ahead")
	assert_true(h.behind_label.text.begins_with(str(s.names[1]).left(RacePanel.TOWER_NAME)), "who is behind")
	s.queue_free()

func test_place_change_flashes_but_hardly_moves() -> void:
	var s := _session()
	var h := _hud(s)
	s.set_physics_process(false)
	s.on_event("race_go", [])
	s.on_event("race_pos", [1, 0, 2, 3])
	h._process(0.016)
	s.on_event("race_pos", [0, 1, 2, 3])
	h._process(0.016)
	assert_eq(h.place_label.text, "1")
	assert_gt(h.place_label.modulate.g, h.place_label.modulate.r, "green: a place gained")
	assert_lt(h.place_label.scale.x, 1.081, "a small pop only")
	s.queue_free()

func test_gaps_and_wrong_way() -> void:
	var m := RedlineHudModel.new()
	for i in 200:
		m.timing.clock += 0.05
		m.timing.observe(0, 10.0 + i * 2.0, 1000.0)
		m.timing.observe(1, 40.0 + i * 2.0, 1000.0)
	assert_near(absf(m.timing.gap(0, 1)), 0.75, 0.3, "30 m at 40 m/s")
	var s := _session()
	var h := _hud(s)
	s.set_physics_process(false)
	s.on_event("race_go", [])
	var car := s.karts[0] as RedlineCar
	car.ball.linear_velocity = -car.forward_dir() * 20.0
	for i in 70:
		h.model.update(s, 1.0 / 60.0)
	assert_true(h.model.wrong_way, "driving backwards for a second")
	h._process(0.016)
	assert_eq(h.warn.text, "WRONG WAY")
	s.queue_free()

func test_a_respawn_elsewhere_is_not_the_wrong_way() -> void:
	var s := _session({"track": "glacier_pass"})
	var h := _hud(s)
	s.set_physics_process(false)
	s.on_event("race_go", [])
	var car := s.karts[0] as RedlineCar
	var path := (s.arena as RaceTrack).path
	for at: float in [100.0, 1700.0]:
		car.respawn_at(path.pos_at(at), path.heading_at(at))
		car.ball.linear_velocity = path.dir_at(at) * 40.0
		for i in 70:
			h.model.update(s, 1.0 / 60.0)
		assert_false(h.model.wrong_way, "driving forwards at %d m" % int(at))
	s.queue_free()

func test_best_lap_is_saved_and_called_out() -> void:
	Prefs.set_value("profile", "best_laps", {}, false)
	var s := _session()
	var h := _hud(s)
	s.set_physics_process(false)
	s.on_event("race_go", [])
	s.on_event("race_lap", [0, 1, 61.234])
	assert_near(RacePanel.best_lap("proving_ground"), 61.234, 0.001)
	assert_true(h.notice.text.contains("1:01.23"), h.notice.text)
	s.on_event("race_lap", [0, 2, 60.0])
	h._process(0.016)
	assert_eq(h.delta_label.text, "-1.23", "against the best before it")
	Prefs.set_value("profile", "best_laps", {}, false)
	s.queue_free()

func test_the_button_offers_the_second_tap() -> void:
	var s := _session()
	var h := _hud(s, true)
	s.set_physics_process(false)
	s.on_event("race_go", [])
	var car := s.karts[0] as RedlineCar
	var t := h.touch as RedlineTouch
	car.nitro = 1.0
	h._process(0.016)
	assert_eq(t.button_label("fire"), "NITRO")
	car._light()
	h._process(0.016)
	assert_eq(t.button_label("fire"), "BLAST", "a full tank: again at once")
	car._since_tap = 1.0
	car.nitro = 0.8
	h._process(0.016)
	assert_eq(t.button_label("fire"), "NITRO", "not yet")
	var mark := car.nitro_mark()
	assert_eq((t.ring.material as ShaderMaterial).get_shader_parameter(&"zone"), mark, "the ring shows where")
	car.nitro = (mark.x + mark.y) * 0.5
	h._process(0.016)
	assert_eq(t.button_label("fire"), "TAP!", "now")
	car.nitro = mark.x - 0.02
	h._process(0.016)
	assert_eq(t.button_label("fire"), "NITRO", "too late")
	s.queue_free()

func test_layout_never_overlaps_the_thumbs() -> void:
	for spec: Array in [[Rect2(60, 0, 1480, 720), 267.0], [Rect2(0, 0, 1280, 720), 200.0], [Rect2(40, 0, 1520, 720), 300.0]]:
		for mirror: bool in [false, true]:
			var touch := TouchControls.customise(RedlineTouch.layout_for(spec[0], spec[1], 1.0), RedlineTouch.NAMES, spec[0], spec[1], {"left_handed": mirror})
			var lay := RedlineHudLayout.compute(spec[0], touch, mirror)
			for key: String in lay:
				assert_true((spec[0] as Rect2).grow(1.0).encloses(lay[key]), "%s on screen (%s)" % [key, spec])
				for b in RedlineTouch.NAMES:
					if key == "feed":
						continue
					assert_false((lay[key] as Rect2).intersects(touch[b]), "%s clear of %s (%s, mirror %s)" % [key, b, spec, mirror])
			for a: String in ["place", "lap", "map", "clock", "gaps", "pause", "speed"]:
				for c: String in ["place", "lap", "map", "clock", "gaps", "pause", "speed"]:
					assert_true(a == c or not (lay[a] as Rect2).intersects(lay[c]), "%s and %s apart (%s)" % [a, c, spec])

func test_pause_works_and_gives_the_race_back() -> void:
	var s := _session()
	var h := _hud(s, true)
	s.on_event("race_go", [])
	await physics_frames(2)
	h.pause_button.pressed.emit()
	await get_tree().process_frame
	assert_true(h.pause_menu != null and h.pause_menu.is_visible_in_tree(), "the II button opens Pause")
	assert_true(get_tree().paused, "offline it pauses")
	var left := [false]
	h.leave_requested.connect(func() -> void: left[0] = true)
	(h.pause_menu.find_child("HowTo", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	var how := h.find_children("Tip0", "Label", true, false)
	assert_true(how.size() == 1 and RedlineHud.TIPS[0].ends_with((how[0] as Label).text), "How to play explains REDLINE")
	(how[0].owner if how[0].owner != null else h.get_child(h.get_child_count() - 1)).call("close")
	(h.pause_menu as Screen).go_back()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(get_tree().paused, "Resume: the race runs on")
	h.open_pause()
	await get_tree().process_frame
	h.pause_menu.emit_signal("leave_requested")
	assert_true(left[0], "Leave reaches the scene")
	get_tree().paused = false
	s.queue_free()

func test_photo_mode_has_a_clean_picture() -> void:
	var s := _session()
	var h := _hud(s)
	s.on_event("race_go", [])
	await physics_frames(3)
	h.open_photo_mode()
	assert_true(h.photo != null, "photo mode opens")
	assert_false(s.redline_fx.overlay.visible, "no streaks across the photo")
	h.photo.exit()
	await physics_frames(2)
	assert_true(s.redline_fx.overlay.visible, "back in the race")
	s.queue_free()

func test_countdown_shows_three_lights_only() -> void:
	var s := _session()
	var h := _hud(s)
	s.set_physics_process(false)
	s.on_event("race_count", [6])
	h._process(0.016)
	assert_eq(h.count_label.text, "", "the fly-by has no numbers")
	s.on_event("race_count", [2])
	h._process(0.016)
	assert_eq(h.count_label.text, "2")
	s.on_event("race_go", [])
	h._process(0.016)
	assert_eq(h.count_label.text, "GO!")
	s.queue_free()

func test_back_to_road_button_when_stopped() -> void:
	var s := _session()
	var h := _hud(s, true)
	h._process(1.0 / 60.0)
	assert_false(h.reset_button.visible, "not on the grid")
	s.on_event("race_go", [])
	for i in 60:
		h._process(1.0 / 60.0)
	assert_false(h.reset_button.visible, "not while pulling away")
	for i in 60:
		h._process(1.0 / 60.0)
	assert_true(h.reset_button.visible, "stopped for a while: offered")
	h.reset_button.pressed.emit()
	var held := 0
	for i in 60:
		var f := InputFrame.new()
		(h.touch as RedlineTouch).merge_into(f)
		held += 1 if f.rear_modifier else 0
	assert_gt(float(held) / 60.0, (load("res://data/redline/race_rules.tres") as Resource).get("hold_s"), "held long enough for the rules")
	assert_lt(held, 60.0, "then let go")
	s.queue_free()

func test_card_then_results() -> void:
	var s := _session()
	var h := _hud(s)
	var got := {}
	h.card_closed.connect(func(r: Dictionary) -> void: got.merge(r))
	s.on_event("race_go", [])
	s.on_event("race_lap", [0, 1, 50.0])
	s.on_event("race_finish", [0, 1, 101.5])
	s.on_event("race_result", [0, {"place": 1, "finished": true, "time": 101.5, "best_lap": 50.0, "top_speed": 216.0,
		"drift_m": 321.0, "near_misses": 0, "air_s": 0.0, "nitro_uses": 2, "clean": true}])
	for i in 200:
		h._process(1.0 / 60.0)
	assert_true(h.card != null, "the card comes after a moment")
	assert_eq((h.card.values["place"] as Label).text, "1ST")
	assert_eq((h.card.values["time"] as Label).text, "1:41.50")
	assert_eq((h.card.values["top_speed"] as Label).text, "216 km/h")
	assert_eq((h.card.values["drift_m"] as Label).text, "321 m")
	assert_true(h.results == null, "results wait for it")
	h.card.continue_button.pressed.emit()
	assert_true(h.results is RedlineRewardsScreen, "offline the race ends and the rewards open")
	assert_near(float((h.results as RedlineRewardsScreen).result.get("drift_m", 0.0)), 321.0, 0.1, "with the numbers I drove")
	assert_eq(int((h.results as RedlineRewardsScreen).race_rows.size()), 4, "and the whole field")
	assert_true(h.card == null and not h.pause_button.visible, "nothing left over it")
	assert_near(float(got.get("time", 0.0)), 101.5, 0.01, "the card's numbers go on to the rewards")
	var asked := [false]
	h.rematch_requested.connect(func() -> void: asked[0] = true)
	h.results.emit_signal("rematch_requested")
	assert_true(asked[0], "rematch still reaches the scene")
	s.queue_free()
