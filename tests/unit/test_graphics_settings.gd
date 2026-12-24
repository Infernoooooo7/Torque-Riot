extends TestCase
## M5-04: presets apply at runtime, custom overrides, persistence to user://settings.cfg.

const TMP := "user://test_settings.cfg"

func before_each() -> void:
	DirAccess.remove_absolute(TMP)
	GraphicsSettings.save_path = TMP

func after_each() -> void:
	GraphicsSettings.save_path = GraphicsSettings.SAVE_PATH
	GraphicsSettings.overrides.clear()
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()
	DirAccess.remove_absolute(TMP)

func test_all_four_presets_exist_and_scale() -> void:
	for n in ["LOW", "MEDIUM", "HIGH", "ULTRA"]:
		assert_true(GraphicsSettings.PRESETS.find(n) != null, n)
	var low := GraphicsSettings.PRESETS.find("LOW")
	var ultra := GraphicsSettings.PRESETS.find("ULTRA")
	assert_lt(low.render_scale, ultra.render_scale)
	assert_lt(float(low.rain_amount), float(ultra.rain_amount))
	assert_true(low.moon_shadows, "every level casts sun shadows (2.14, the owner's graphics brief)")
	assert_lt(low.shadow_atlas, ultra.shadow_atlas)
	assert_true(ultra.headlight_shadows)

func test_runtime_switch_changes_viewport() -> void:
	GraphicsSettings.set_preset("LOW")
	assert_near(get_viewport().scaling_3d_scale, 0.6, 0.001)
	assert_eq(GraphicsSettings.current.fps_cap, 30, "30 fps cap on LOW (applied when a display exists)")
	assert_eq(get_viewport().screen_space_aa, Viewport.SCREEN_SPACE_AA_FXAA)
	GraphicsSettings.set_preset("ULTRA")
	assert_near(get_viewport().scaling_3d_scale, 1.0, 0.001)
	assert_eq(get_viewport().msaa_3d, Viewport.MSAA_4X)

func test_custom_override_and_persistence() -> void:
	GraphicsSettings.set_preset("HIGH")
	GraphicsSettings.set_override("render_scale", 0.7)
	assert_near(GraphicsSettings.current.render_scale, 0.7, 0.001)
	assert_true(GraphicsSettings.current.headlight_shadows, "rest of HIGH kept")
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(TMP), OK, "saved")
	assert_eq(cfg.get_value("graphics", "preset"), "HIGH")
	GraphicsSettings.preset_name = "LOW"
	GraphicsSettings.overrides.clear()
	GraphicsSettings.load_settings()
	assert_eq(GraphicsSettings.preset_name, "HIGH", "loaded back")
	assert_near(float(GraphicsSettings.overrides.get("render_scale", 0.0)), 0.7, 0.001)

func test_changed_signal() -> void:
	var got: Array = []
	GraphicsSettings.changed.connect(func(p: GraphicsPreset) -> void: got.append(p.name), CONNECT_ONE_SHOT)
	GraphicsSettings.set_preset("LOW")
	assert_eq(got, ["LOW"])

## Hotfix (owner's phone stuck at 60): High runs at 120, Ultra follows the display's own refresh rate
## (0 = no engine cap; vsync / Android frame pacing hold it to the panel), and Settings offers both.
func test_high_refresh_presets() -> void:
	assert_eq(GraphicsSettings.PRESETS.find("HIGH").fps_cap, 120, "HIGH = 120 fps")
	assert_eq(GraphicsSettings.PRESETS.find("ULTRA").fps_cap, 0, "ULTRA = match the display")
	assert_false(ProjectSettings.get_setting("display/window/frame_pacing/android/enable_frame_pacing", true),
		"Android frame pacing off (1.0.36: it held the panel at 60 Hz; DisplayRate asks instead)")
	var s: Node = load("res://src/ui/settings.tscn").instantiate()
	add_child(s)
	await get_tree().process_frame
	var opt := s.find_child("FpsCap", true, false) as OptionButton
	var labels: Array = []
	for i in opt.item_count:
		labels.append(opt.get_item_text(i))
	assert_true(labels.has("120 fps") and labels.has("Max (display)"), "cap choices: %s" % str(labels))
	s.queue_free()
