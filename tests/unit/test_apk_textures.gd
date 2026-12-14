extends TestCase
## Mobile pass (0.11.4): themed-map materials don't use ambient-occlusion maps (an extra texture read on
## every pixel for a subtle effect), and the Android export leaves those AO files out (~1.4 MB each).
## The harbor's wet asphalt and container metal still use theirs.

const HARBOR_AO := ["asphalt_track", "rusty_metal_02"]

func test_themed_materials_skip_ao() -> void:
	var m := ThemeKit.pbr("snow_02", 0.3)
	assert_false(m.ao_enabled, "no AO map on themed materials")

func test_android_export_leaves_unused_ao_out() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var excl := str(cfg.get_value("preset.0", "exclude_filter", ""))
	var dir := DirAccess.open("res://assets/textures")
	for slug in dir.get_directories():
		var pattern := "assets/textures/%s/*_ao.jpg" % slug
		if HARBOR_AO.has(slug):
			assert_false(excl.contains(pattern), slug + ": the harbor still needs its AO")
		else:
			assert_true(excl.contains(pattern), slug + ": AO left out of the APK")
