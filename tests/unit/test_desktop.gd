extends TestCase
## PC build (owner, 2026-12-13): the Windows build (RTX 4050 laptop) runs Godot's desktop renderer (Forward+) with
## an EPIC preset the phone can't run: real-time GI (SDFGI), volumetric fog, screen-space reflections,
## SSAO/SSIL. Android keeps the Mobile renderer. Keyboard + mouse + gamepad. Same LAN protocol.

func test_renderer_per_platform() -> void:
	# Base stays Mobile (Android, M0-02); the Windows build overrides to Forward+ (feature tag "windows").
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://project.godot"), OK)
	assert_eq(str(cfg.get_value("rendering", "renderer/rendering_method", "")), "mobile", "base / Android: Mobile")
	assert_eq(str(cfg.get_value("rendering", "renderer/rendering_method.windows", "")), "forward_plus", "Windows: Forward+")

func test_epic_preset_is_desktop_only() -> void:
	var epic := GraphicsSettings.PRESETS.find("EPIC")
	assert_true(epic != null, "EPIC preset exists")
	assert_true(epic.desktop_only and epic.sdfgi and epic.volumetric_fog and epic.ssr and epic.ssao, "EPIC = the desktop effects")
	var ultra := GraphicsSettings.PRESETS.find("ULTRA")
	assert_false(ultra.sdfgi or ultra.volumetric_fog or ultra.ssr, "phone presets stay phone-safe")
	assert_true(GraphicsSettings.preset_names(true).has("EPIC"), "PC lists EPIC")
	assert_false(GraphicsSettings.preset_names(false).has("EPIC"), "the phone doesn't")
	assert_eq(GraphicsSettings.default_preset_for(true), "EPIC", "PC starts on EPIC")
	assert_eq(GraphicsSettings.default_preset_for(false), GraphicsSettings.PRESETS.default_preset, "phone default unchanged")

func test_desktop_effects_only_with_the_desktop_renderer() -> void:
	var env := Environment.new()
	var epic := GraphicsSettings.PRESETS.find("EPIC")
	GreyboxArena.apply_desktop_effects(env, epic, true, 0.004)
	assert_true(env.sdfgi_enabled and env.volumetric_fog_enabled and env.ssr_enabled and env.ssao_enabled, "EPIC on Forward+: on")
	assert_gt(env.volumetric_fog_density, 0.0, "volumetric fog has density")
	GreyboxArena.apply_desktop_effects(env, epic, false, 0.004)
	assert_false(env.sdfgi_enabled or env.volumetric_fog_enabled or env.ssr_enabled or env.ssao_enabled, "Mobile renderer: off")

func test_mouse_and_gamepad_bindings() -> void:
	var has_mouse := func(action: String, button: MouseButton) -> bool:
		for ev in InputMap.action_get_events(action):
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == button:
				return true
		return false
	assert_true(has_mouse.call("fire", MOUSE_BUTTON_LEFT), "left click fires")
	assert_true(has_mouse.call("rear", MOUSE_BUTTON_RIGHT), "right click = rear")
	var pads := 0
	for ev in InputMap.action_get_events("fire"):
		if ev is InputEventJoypadButton:
			pads += 1
	assert_gt(float(pads), 0.0, "gamepad fire")
	assert_true(InputMap.has_action("fullscreen"), "F11 fullscreen")

func test_windows_export_preset() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var found := false
	for sec in cfg.get_sections():
		if sec.begins_with("preset.") and not sec.ends_with(".options") and str(cfg.get_value(sec, "platform", "")) == "Windows Desktop":
			found = true
			assert_true(str(cfg.get_value(sec, "export_path", "")).ends_with(".exe"), "exports an .exe")
	assert_true(found, "Windows export preset")
