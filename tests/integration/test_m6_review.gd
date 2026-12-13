extends TestCase
## Regression tests for the M6 final review: overlays over a paused match, one back gesture = one
## screen, no keyboard pop-up on entry, LAN results back to the lobby, HUD inside the safe area,
## vibration strength.

const LANE_Z := 34.0

func after_each() -> void:
	get_tree().paused = false
	TouchControls.test_safe_rect = Rect2()
	Prefs.set_value("access", "haptics", 1.0, false)

func _practice() -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": "scrap_brawl", "bots": 1, "seed": 9}, {1: {"name": "Me"}})
	s.create_presentation(true)
	return s

func _back_gesture() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)

func test_layout_editor_works_over_paused_practice() -> void:
	var s := _practice()
	s.hud.open_pause()
	await get_tree().process_frame
	assert_true(get_tree().paused)
	var pause: Screen = s.hud.pause_menu
	pause.call("open_settings")
	await get_tree().process_frame
	var settings := Screen.top()
	settings.call("show_tab", "Controls")
	(settings.find_child("EditLayout", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	var editor := Screen.top()
	assert_true(editor != settings and editor.get("touch") != null, "editor opened on top")
	assert_true(editor.can_process(), "editor runs while the match is paused")
	await get_tree().create_timer(Screen.ENTER_S + 0.1, true).timeout
	assert_near(editor.modulate.a, 1.0, 0.01, "editor faded in (not stuck invisible)")
	s.queue_free()

func test_one_back_gesture_closes_one_screen() -> void:
	var s := _practice()
	_back_gesture()  # in a match with no menu open: opens Pause
	await get_tree().process_frame
	assert_true(s.hud.pause_menu != null and is_instance_valid(s.hud.pause_menu), "back gesture pauses")
	var pause: Screen = s.hud.pause_menu
	pause.call("open_settings")
	await get_tree().process_frame
	var settings := Screen.top()
	_back_gesture()
	await get_tree().process_frame
	assert_false(is_instance_valid(settings) and settings.is_inside_tree(), "settings closed")
	assert_true(is_instance_valid(pause) and pause.is_inside_tree(), "pause still open")
	assert_true(get_tree().paused, "still paused")
	_back_gesture()
	await get_tree().process_frame
	assert_false(is_instance_valid(pause) and pause.is_inside_tree(), "second gesture closes pause")
	assert_false(get_tree().paused, "resumed")
	s.queue_free()

func test_no_text_field_focused_on_entry() -> void:
	for path in ["res://src/ui/garage.tscn", "res://src/ui/host_join.tscn"]:
		var sc: Screen = load(path).instantiate()
		add_child(sc)
		await get_tree().process_frame
		await get_tree().process_frame
		var f := get_viewport().gui_get_focus_owner()
		assert_true(f != null, path + ": something focused for gamepad")
		assert_false(f is LineEdit, path + ": no keyboard pop-up on entry")
		sc.queue_free()
		await get_tree().process_frame

func test_lan_host_results_back_to_lobby() -> void:
	var r: Screen = load("res://src/ui/results_screen.tscn").instantiate()
	r.set("standings", [[0, "Ana", 3]])
	r.set("can_rematch", true)
	r.set("lan", true)
	var fired := [false]
	r.connect("lobby_requested", func() -> void: fired[0] = true)
	add_child(r)
	await get_tree().process_frame
	var b := r.find_child("Lobby", true, false) as Button
	assert_true(b != null and b.visible, "host sees Back to lobby")
	b.pressed.emit()
	assert_true(fired[0])
	r.queue_free()
	var c: Screen = load("res://src/ui/results_screen.tscn").instantiate()
	c.set("standings", [[0, "Ana", 3]])
	c.set("lan", true)
	add_child(c)
	await get_tree().process_frame
	assert_false((c.find_child("Lobby", true, false) as Button).visible, "clients wait for the host")
	c.queue_free()

func test_hud_stays_inside_safe_area() -> void:
	var vp := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2(90, 30), vp - Vector2(180, 60))  # notch left/right, bars top/bottom
	TouchControls.test_safe_rect = safe
	var s := _practice()
	await get_tree().process_frame
	await get_tree().process_frame
	for n in ["Timer", "PauseButton", "Speed", "Plates", "Minimap", "Scores", "Weapon", "Caption"]:
		var c := s.hud.find_child(n, true, false) as Control
		assert_true(safe.grow(1.0).encloses(c.get_global_rect()), "%s inside the safe area (%s)" % [n, c.get_global_rect()])
	s.queue_free()

func test_vibration_strength() -> void:
	Prefs.set_value("access", "haptics", 0.0, false)
	var s := CombatHarness.session(self, {"glass_hull": true})
	var me := s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), PI * 0.5)
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), PI * 0.5, "B")
	s.create_presentation(false)
	await physics_frames(3)
	s.combat.try_hit(b, me, Vector3(10, 0, LANE_Z))
	await physics_frames(1)
	assert_eq(s.juice.haptic_calls.size(), 0, "vibration 0 = off")
	assert_gt(s.juice.shake_left_ms, 0.0, "the rest of the hit feedback still runs")
	s.queue_free()
