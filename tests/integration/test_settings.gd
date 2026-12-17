extends TestCase
## M6-03: Settings screen changes (graphics preset/advanced/render scale/FPS cap, audio bus volumes,
## touch layout editor move/resize, opacity, left-handed) save to user:// and load back.

const TMP := "user://test_settings_screen.cfg"
var _old_prefs_path: String

func before_each() -> void:
	DirAccess.remove_absolute(TMP)
	_old_prefs_path = Prefs.save_path
	Prefs.save_path = TMP
	GraphicsSettings.save_path = TMP
	Prefs.load_prefs()
	Prefs.apply_all()

func after_each() -> void:
	DirAccess.remove_absolute(TMP)
	Prefs.save_path = _old_prefs_path
	Prefs.load_prefs()
	Prefs.apply_all()
	GraphicsSettings.save_path = GraphicsSettings.SAVE_PATH
	GraphicsSettings.overrides.clear()
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func _settings(tab: String) -> Screen:
	var s: Screen = load("res://src/ui/settings.tscn").instantiate()
	add_child(s)
	await get_tree().process_frame
	s.call("show_tab", tab)
	await get_tree().process_frame
	return s

func test_graphics_controls_save_and_load() -> void:
	var s := await _settings("Graphics")
	var preset := s.find_child("Preset", true, false) as OptionButton
	preset.select(2)
	preset.item_selected.emit(2)  # HIGH
	await get_tree().process_frame
	(s.find_child("RenderScale", true, false) as HSlider).value = 0.65
	var fps := s.find_child("FpsCap", true, false) as OptionButton
	fps.select(0)
	fps.item_selected.emit(0)  # 30 fps
	(s.find_child("Adv_glow", true, false) as CheckButton).button_pressed = false
	assert_eq(GraphicsSettings.preset_name, "HIGH")
	assert_near(GraphicsSettings.current.render_scale, 0.65, 0.001)
	assert_eq(GraphicsSettings.current.fps_cap, 30)
	assert_false(GraphicsSettings.current.glow)
	# Load back from disk.
	GraphicsSettings.preset_name = "LOW"
	GraphicsSettings.overrides.clear()
	GraphicsSettings.load_settings()
	GraphicsSettings.apply()
	assert_eq(GraphicsSettings.preset_name, "HIGH", "preset saved")
	assert_near(GraphicsSettings.current.render_scale, 0.65, 0.001, "render scale saved")
	assert_eq(GraphicsSettings.current.fps_cap, 30, "fps cap saved")
	assert_false(GraphicsSettings.current.glow, "advanced toggle saved")
	s.queue_free()

func test_audio_sliders_set_buses_and_persist() -> void:
	var s := await _settings("Audio")
	(s.find_child("Vol_Music", true, false) as HSlider).value = 0.25
	(s.find_child("Vol_SFX", true, false) as HSlider).value = 0.0
	var music := AudioServer.get_bus_index("Music")
	assert_near(AudioServer.get_bus_volume_db(music), linear_to_db(0.25), 0.1, "Music bus follows the slider")
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "0 mutes")
	Prefs.load_prefs()
	assert_near(float(Prefs.get_value("audio", "Music")), 0.25, 0.001, "saved")
	s.queue_free()

func test_touch_opacity_and_left_handed_persist_and_apply() -> void:
	var s := await _settings("Controls")
	(s.find_child("TouchOpacity", true, false) as HSlider).value = 0.4
	(s.find_child("LeftHanded", true, false) as CheckButton).button_pressed = true
	Prefs.load_prefs()
	assert_near(float(Prefs.get_value("touch", "opacity")), 0.4, 0.001)
	assert_true(bool(Prefs.get_value("touch", "left_handed")))
	var tc := TouchControls.new()
	tc.size = Vector2(1600, 900)
	add_child(tc)
	await get_tree().process_frame
	var fire: Rect2 = tc.rects["fire"]
	var zone: Rect2 = tc.rects["stick_zone"]
	assert_lt(fire.get_center().x, 800.0, "left-handed: Fire on the left")
	assert_gt(zone.get_center().x, 800.0, "left-handed: stick on the right")
	assert_near(float(tc.custom["opacity"]), 0.4, 0.001)
	tc.queue_free()
	s.queue_free()

func test_layout_editor_drag_resize_save_load() -> void:
	var ed: Screen = load("res://src/ui/touch_layout_editor.tscn").instantiate()
	add_child(ed)
	await get_tree().process_frame
	var tc: TouchControls = ed.get("touch")
	var fire: Rect2 = tc.rects["fire"]
	var start := fire.get_center()
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.position = start
	press.pressed = true
	assert_true(tc.handle_event(press), "editor picks up Fire")
	assert_eq(tc.selected, "fire")
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = start + Vector2(-200, -150)
	tc.handle_event(drag)
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.position = drag.position
	release.pressed = false
	tc.handle_event(release)
	var moved: Rect2 = tc.rects["fire"]
	assert_near(moved.get_center().x, start.x - 200.0, 2.0, "moved left")
	assert_near(moved.get_center().y, start.y - 150.0, 2.0, "moved up")
	(ed.find_child("Size", true, false) as HSlider).value = 1.4
	var bigger: Rect2 = tc.rects["fire"]
	assert_gt(bigger.size.x, fire.size.x * 1.3, "resized")
	(ed.find_child("Save", true, false) as Button).pressed.emit()
	# A fresh in-match TouchControls loads the saved layout from disk.
	Prefs.load_prefs()
	var game := TouchControls.new()
	add_child(game)
	await get_tree().process_frame
	var loaded: Rect2 = game.rects["fire"]
	assert_near(loaded.get_center().x, bigger.get_center().x, 2.0, "saved position loads back")
	assert_near(loaded.size.x, bigger.size.x, 1.0, "saved size loads back")
	game.queue_free()
	ed.queue_free()

func test_reset_layout_restores_defaults() -> void:
	Prefs.set_value("touch", "buttons", {"fire": {"offset": Vector2(-0.2, -0.2), "scale": 1.5}})
	var s := await _settings("Controls")
	(s.find_child("ResetLayout", true, false) as Button).pressed.emit()
	assert_eq((Prefs.get_value("touch", "buttons") as Dictionary).size(), 0, "layout cleared")
	s.queue_free()

## PHONE-REPORT: Graphics > Copy phone report puts the report on the clipboard (headless has no
## clipboard, so PhoneReport.last_copied is checked), confirms, and Show displays it read-only.
func test_copy_phone_report_and_show_it() -> void:
	Prefs.set_value("profile", "name", "ZebraPilot77")
	PhoneReport.last_copied = ""
	var s := await _settings("Graphics")
	var copy := s.find_child("CopyReport", true, false) as Button
	assert_true(copy != null, "Copy phone report button")
	copy.pressed.emit()
	assert_true(PhoneReport.last_copied.begins_with(PhoneReport.TITLE), PhoneReport.last_copied)
	assert_false(PhoneReport.last_copied.contains("ZebraPilot77"), "no player name")
	var status := s.find_child("ReportStatus", true, false) as Label
	assert_eq(status.text, PhoneReport.COPIED_TEXT)
	var box := s.find_child("ReportText", true, false) as TextEdit
	assert_false(box.visible, "report hidden until Show")
	(s.find_child("ShowReport", true, false) as CheckButton).button_pressed = true
	assert_true(box.visible, "Show displays the report")
	assert_false(box.editable, "read-only")
	assert_true(box.text.begins_with(PhoneReport.TITLE), box.text)
	assert_true(load("res://ui/theme.tres").has_stylebox("read_only", "TextEdit"), "styled by the theme")
	s.queue_free()
