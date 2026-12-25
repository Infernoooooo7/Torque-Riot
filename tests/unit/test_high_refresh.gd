extends TestCase
## 1.0.25: the phone really runs at 120 / 144 / 165 Hz. Android frame pacing (Swappy) was in its
## "auto" mode, which picks the frame rate itself and settles on 60; it now honours the chosen cap, and
## the game asks Android for the refresh rate that cap needs. An FPS + Hz counter shows what you get, and
## the top preset, RTX UNLOCKED, turns everything the phone's renderer has up to the maximum.

const TMP := "user://test_settings_hz.cfg"

func before_each() -> void:
	DirAccess.remove_absolute(TMP)
	GraphicsSettings.save_path = TMP

func after_each() -> void:
	GraphicsSettings.save_path = GraphicsSettings.SAVE_PATH
	GraphicsSettings.overrides.clear()
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()
	DirAccess.remove_absolute(TMP)
	Prefs.set_value("access", "show_fps", false)

func test_frame_pacing_leaves_the_refresh_rate_to_the_game() -> void:
	# 1.0.36, owner's phone report (OnePlus 15R, 1.0.35): with Swappy on (mode 0) the panel stayed at
	# 60 Hz although the game asked 165, and the game measured 31 fps (Swappy halving to 30). Swappy
	# votes its own surface frame rate over the game's: off, so DisplayRate's request is the only vote.
	assert_false(ProjectSettings.get_setting("display/window/frame_pacing/android/enable_frame_pacing", true),
		"Android frame pacing (Swappy) off: it held the panel at 60 Hz and halved to 30 fps")

func test_refresh_verdict_for_the_counter() -> void:
	assert_eq(DisplayRate.verdict(165.0, 165.0), "", "got what was asked: nothing to say")
	assert_eq(DisplayRate.verdict(0.0, 60.0), "", "nothing asked")
	assert_true(DisplayRate.verdict(165.0, 60.0).contains("kept 60 Hz"), "phone ignored the request: say so")
	assert_true(DisplayRate.verdict(165.0, 60.0).contains("Screen refresh rate"), "and where the player can allow it")

func test_refresh_is_asked_again_when_the_game_resumes() -> void:
	var before := DisplayRate.request_calls
	GraphicsSettings.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await get_tree().process_frame
	assert_gt(DisplayRate.request_calls, before, "back from the background: ask for the refresh rate again")

func test_high_refresh_choices() -> void:
	var caps: Array = (load("res://src/ui/settings.gd") as GDScript).get_script_constant_map()["FPS_CAPS"]
	for c in [60, 90, 120, 144, 165, 0]:
		assert_true(caps.has(c), "cap %d offered" % c)

func test_the_refresh_rate_asked_of_the_display() -> void:
	var panel := PackedFloat32Array([60.0, 90.0, 120.0, 165.0])
	assert_near(DisplayRate.wanted_hz(120, panel), 120.0, 0.01, "120 fps: the 120 Hz mode")
	assert_near(DisplayRate.wanted_hz(144, panel), 165.0, 0.01, "144 fps: the next mode up")
	assert_near(DisplayRate.wanted_hz(0, panel), 165.0, 0.01, "Max: the fastest mode")
	assert_near(DisplayRate.wanted_hz(30, panel), 60.0, 0.01, "30 fps still runs the panel at 60")
	assert_near(DisplayRate.wanted_hz(165, PackedFloat32Array([60.0, 120.0])), 120.0, 0.01, "a 120 Hz panel tops out at 120")
	assert_near(DisplayRate.wanted_hz(120, PackedFloat32Array()), 0.0, 0.01, "unknown panel: ask nothing")

func test_rtx_unlocked_is_the_top_preset() -> void:
	var rtx := GraphicsSettings.PRESETS.find("RTX UNLOCKED")
	var ultra := GraphicsSettings.PRESETS.find("ULTRA")
	assert_true(rtx != null, "RTX UNLOCKED exists")
	assert_false(rtx.forward_plus_only, "offered in the phone build")
	assert_true(GraphicsSettings.available_presets().has("RTX UNLOCKED"), "listed in Settings")
	assert_gt(rtx.render_scale, ultra.render_scale - 0.001)
	assert_eq(rtx.msaa, 4)
	assert_gt(float(rtx.shadow_atlas), float(ultra.shadow_atlas) - 1.0)
	assert_gt(rtx.shadow_distance, ultra.shadow_distance)
	assert_gt(rtx.particle_scale, ultra.particle_scale - 0.001)
	assert_eq(rtx.fps_cap, 0, "runs at the display's top refresh rate")
	assert_eq(rtx.anisotropy, 16, "sharpest textures at a glancing angle")
	assert_near(rtx.lod_threshold, 0.0, 0.001, "full-detail meshes at any distance")
	GraphicsSettings.set_preset("RTX UNLOCKED")
	assert_eq(get_viewport().anisotropic_filtering_level, Viewport.ANISOTROPY_16X)
	assert_near(get_viewport().mesh_lod_threshold, 0.0, 0.001)
	GraphicsSettings.set_preset("MEDIUM")
	assert_ne(get_viewport().anisotropic_filtering_level, Viewport.ANISOTROPY_16X, "lighter presets stay lighter")

func test_fps_counter() -> void:
	assert_false(bool(Prefs.DEFAULTS.sections["access"]["show_fps"]), "off by default")
	var o := DebugOverlay.new()
	add_child(o)
	await get_tree().process_frame
	var counter := o.find_child("FpsCounter", true, false) as Label
	assert_true(counter != null and not counter.visible, "hidden until asked for")
	Prefs.set_value("access", "show_fps", true)
	for i in 40:
		await get_tree().process_frame
	assert_true(counter.visible, "shown")
	assert_true(counter.text.contains("FPS") and not counter.text.contains("Hz"), "the frame rate only (2.0.2, owner): " + counter.text)
	var status := DisplayRate.status
	DisplayRate.status = DisplayRate.verdict(165.0, 60.0)
	o.call("_update_counter", 1.0)
	assert_false(counter.text.contains("phone kept"), "no advice over the race; the phone report has it: " + counter.text)
	DisplayRate.status = status
	var s: Node = load("res://src/ui/settings.tscn").instantiate()
	add_child(s)
	await get_tree().process_frame
	assert_true(s.find_child("ShowFps", true, false) != null, "a Show FPS switch in Settings > Graphics")
	s.queue_free()
	o.queue_free()

class Mode extends RefCounted:
	var id: int
	var hz: float
	var w: int
	func _init(p_id: int, p_hz: float, p_w: int) -> void:
		id = p_id
		hz = p_hz
		w = p_w
	func getModeId() -> int:
		return id
	func getRefreshRate() -> float:
		return hz
	func getPhysicalWidth() -> int:
		return w

class Attrs extends RefCounted:  ## the layout params, their class and the field in one
	var id: int = 0
	func getClass() -> Object:
		return self
	func getField(f: String) -> Object:
		return self if f == "preferredDisplayModeId" else null
	func setInt(on: Object, v: int) -> void:
		(on as Attrs).id = v

class FakeWindow extends RefCounted:
	var attrs := Attrs.new()
	var applied: int = 0
	func getAttributes() -> Object:
		return attrs
	func setAttributes(a: Object) -> void:
		applied = (a as Attrs).id
	func getWindowManager() -> Object:
		return self
	func getDefaultDisplay() -> Object:
		return self
	func getMode() -> Object:
		return Mode.new(1, 60.0, 1272)

## 2.16 (phone reports: "phone kept 60 Hz"): the window itself names the mode, at the size the display has.
func test_the_window_asks_for_the_display_mode() -> void:
	var w := FakeWindow.new()
	var modes := [Mode.new(1, 60.0, 1272), Mode.new(7, 165.0, 1080), Mode.new(8, 165.0, 1272)]
	assert_true(DisplayRate.vote_mode(w, modes, 165.0))
	assert_eq(w.applied, 8)
	assert_false(DisplayRate.vote_mode(w, modes, 144.0), "no such mode: nothing is asked")
	assert_eq(w.applied, 8)
	assert_false(DisplayRate.vote_mode(null, modes, 165.0))
