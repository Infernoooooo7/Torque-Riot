extends TestCase
## Owner: "change the apk icon image, it's kinda lame". Android adaptive icon: 432 px foreground,
## background and monochrome layers + the 192 px legacy icon, all wired into the Android export.

func test_android_export_uses_the_adaptive_icon() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var want := {"main_192x192": 192, "adaptive_foreground_432x432": 432, "adaptive_background_432x432": 432,
		"adaptive_monochrome_432x432": 432}
	for key: String in want:
		var path := str(cfg.get_value("preset.0.options", "launcher_icons/" + key, ""))
		assert_true(path.begins_with("res://assets/icon/"), key + " set (" + path + ")")
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		assert_true(img != null and img.get_width() == want[key] and img.get_height() == want[key], key + " size")
	var fg := Image.load_from_file(ProjectSettings.globalize_path("res://assets/icon/icon_foreground_432.png"))
	assert_eq(fg.get_pixel(2, 2).a, 0.0, "foreground layer is transparent around the car")
	assert_gt(fg.get_pixel(216, 216).a, 0.9, "the car sits in the middle (safe zone)")
