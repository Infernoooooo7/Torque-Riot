extends TestCase
## Realism stage 5 (0.14.4): a "Cinematic" test build — the same game on the Forward+ renderer (SSR, SSAO,
## SSIL, volumetric fog, SDFGI), installed next to the normal app to measure on the phone. It is a
## separate export preset with the "cinematic" feature tag, its own package name, the same signing key.
## The normal (Mobile renderer) build never offers the CINEMATIC preset; the cinematic build starts on it
## and does not offer in-app updates (they would install the normal app).

const CINE := "CINEMATIC"

func after_each() -> void:
	GraphicsSettings.overrides.clear()
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func _preset(cfg: ConfigFile, preset_name: String) -> String:
	for sec in cfg.get_sections():
		if sec.begins_with("preset.") and not sec.ends_with(".options") and cfg.get_value(sec, "name", "") == preset_name:
			return sec
	return ""

func test_cinematic_export_preset_and_renderer_override() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var main := _preset(cfg, "Android")
	var cine := _preset(cfg, "Android Cinematic")
	assert_true(cine != "", "Android Cinematic export preset")
	assert_true(str(cfg.get_value(cine, "custom_features", "")).contains("cinematic"), "feature tag")
	assert_eq(cfg.get_value(cine, "platform"), "Android")
	assert_ne(cfg.get_value(cine + ".options", "package/unique_name"), cfg.get_value(main + ".options", "package/unique_name"),
		"own package: installs next to the normal app")
	assert_true(str(cfg.get_value(cine + ".options", "package/name")).contains("Cinematic"), "named so on the home screen")
	for k in ["version/code", "version/name", "architectures/arm64-v8a"]:
		assert_eq(cfg.get_value(cine + ".options", k), cfg.get_value(main + ".options", k), "same " + k)
	assert_eq(cfg.get_value(cine, "exclude_filter"), cfg.get_value(main, "exclude_filter"), "same files left out")
	assert_eq(str(ProjectSettings.get_setting("rendering/renderer/rendering_method.cinematic", "")), "forward_plus",
		"the cinematic feature switches the renderer to Forward+")
	assert_eq(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")), "mobile", "the normal build stays Mobile")

func test_cinematic_preset_turns_on_the_forward_plus_effects() -> void:
	var c := GraphicsSettings.PRESETS.find(CINE)
	assert_true(c != null, "CINEMATIC preset")
	assert_true(c.ssr and c.ssao and c.ssil and c.volumetric_fog and c.sdfgi, "SSR, SSAO, SSIL, volumetric fog, SDFGI")
	assert_true(c.forward_plus_only, "only where the renderer supports it")
	for n in ["LOW", "MEDIUM", "HIGH", "ULTRA"]:
		var p := GraphicsSettings.PRESETS.find(n)
		assert_false(p.ssr or p.ssao or p.ssil or p.volumetric_fog or p.sdfgi, n + ": Mobile renderer, none of these")
	assert_false(GraphicsSettings.available_presets().has(CINE), "the normal build doesn't offer it")
	assert_true(GraphicsSettings.available_presets(true).has(CINE), "the cinematic build does")
	assert_eq(GraphicsSettings.first_run_preset(true), CINE, "and starts on it")
	assert_eq(GraphicsSettings.first_run_preset(false), GraphicsSettings.PRESETS.default_preset)

func test_arena_environment_follows_the_preset() -> void:
	var a: GreyboxArena = load("res://src/arena/greybox_arena.tscn").instantiate()
	add_child(a)
	await get_tree().process_frame
	a._on_graphics(GraphicsSettings.PRESETS.find(CINE))
	var we := a.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment
	var e := we.environment
	assert_true(e.ssr_enabled and e.ssao_enabled and e.ssil_enabled and e.sdfgi_enabled and e.volumetric_fog_enabled,
		"cinematic effects on")
	assert_gt(e.volumetric_fog_density, 0.0, "fog from the map's own fog")
	a._on_graphics(GraphicsSettings.PRESETS.find("ULTRA"))
	assert_false(e.ssr_enabled or e.ssao_enabled or e.ssil_enabled or e.sdfgi_enabled or e.volumetric_fog_enabled,
		"off again on the Mobile presets")
	a.queue_free()

func test_cinematic_build_skips_in_app_updates() -> void:
	assert_false(Updater.updates_allowed(true), "cinematic build: updates would install the normal app")
	assert_true(Updater.updates_allowed(false))
