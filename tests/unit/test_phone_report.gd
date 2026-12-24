extends TestCase
## PHONE-REPORT (post-1.0): Settings > Copy phone report. A pure builder turns a snapshot into a
## short plain-text report; the collector fills the snapshot from the live game. Offline only.

const TMP := "user://test_phone_report.cfg"
const SECRET_NAME := "ZebraPilot77"

var _old_prefs_path: String

func before_each() -> void:
	DirAccess.remove_absolute(TMP)
	_old_prefs_path = Prefs.save_path
	Prefs.save_path = TMP
	Prefs.load_prefs()

func after_each() -> void:
	DirAccess.remove_absolute(TMP)
	Prefs.save_path = _old_prefs_path
	Prefs.load_prefs()
	Prefs.apply_all()
	TiltSteer.gravity_override = Callable()

func _fixed() -> Dictionary:
	return {
		"game_version": "1.0.34", "godot_version": "4.7.2-stable",
		"model": "OnePlus CPH2645", "os_name": "Android", "os_version": "15", "cpu_count": 8,
		"gpu_name": "Adreno (TM) 750", "gpu_vendor": "Qualcomm", "gpu_api": "Vulkan 1.3.128",
		"render_method": "mobile",
		"screen_size": Vector2i(2780, 1264), "screen_hz": 120.0,
		"panel_rates": PackedFloat32Array([60.0, 90.0, 120.0, 165.0]), "current_hz": 120.0,
		"display_status": "asked 120 Hz",
		"fps_cap_chosen": 0, "fps_cap_effective": 90, "engine_max_fps": 90, "fps_measured": 88.6, "gpu_ms": 7.4,
		"heat_guard": true, "thermal_raw": 2, "thermal_applied": 2,
		"preset": "HIGH", "preset_custom": true, "render_scale": 0.85, "adaptive_scale": 0.8,
		"adaptive_on": true,
		"tex_etc2": true, "tex_astc": true, "tex_astc_hdr": false, "skies_loaded": 7, "skies_total": 7,
		"shaders": "2.14.0: 118 in 14.2 s",
		"steering": "tilt", "tilt_sensitivity": 1.25, "tilt_neutral": 3.5,
		"gravity": Vector3(0.12, 9.7, 1.3),
		"photos": 4, "photo_public": true,
	}

func test_builder_has_every_line_from_a_fixed_snapshot() -> void:
	var text := PhoneReport.build(_fixed())
	var lines := text.split("\n")
	assert_eq(lines[0], PhoneReport.TITLE)
	for label: String in PhoneReport.LINES:
		assert_true(text.contains("\n" + label + ": "), label + " line present:\n" + text)
	for want in ["1.0.34", "4.7.2-stable", "OnePlus CPH2645", "Android 15", "8 CPU cores",
			"Adreno (TM) 750", "Qualcomm", "Vulkan 1.3.128", "mobile",
			"2780x1264", "120 Hz", "60/90/120/165", "asked 120 Hz",
			"chosen Max (display)", "in use 90", "Engine.max_fps 90", "measured 89",
			"on", "MODERATE (2)", "HIGH (custom)", "render scale 0.85", "adaptive 0.80 (on)",
			"ETC2 yes", "ASTC yes", "ASTC HDR no", "skies 7/7 loaded", "Shaders prepared: 2.14.0: 118 in 14.2 s",
			"tilt", "sensitivity 1.25", "neutral 3.5", "gravity (0.12, 9.70, 1.30)",
			"4 saved", "Pictures: yes"]:
		assert_true(text.contains(want), "has %s:\n%s" % [want, text])
	assert_false(text.contains(PhoneReport.NA), "a full snapshot has no n/a:\n" + text)

func test_missing_values_read_na_and_unavailable_thermal_is_named() -> void:
	var text := PhoneReport.build({"thermal_raw": ThermalGuard.UNAVAILABLE, "thermal_applied": ThermalGuard.UNAVAILABLE})
	for label: String in PhoneReport.LINES:
		assert_true(text.contains("\n" + label + ": "), label + " line present:\n" + text)
	assert_true(text.contains("UNAVAILABLE (-1)"), text)
	assert_true(text.contains("Game: " + PhoneReport.NA), text)
	assert_true(text.contains("GPU: " + PhoneReport.NA), text)
	assert_true(text.contains("ASTC HDR " + PhoneReport.NA), text)
	assert_true(text.contains("gravity " + PhoneReport.NA), text)
	assert_true(text.contains("Pictures: " + PhoneReport.NA), text)

## Xvfb reported a NaN / infinite refresh rate (printed as -9223372036854775808 Hz before the fix).
func test_non_finite_numbers_read_na() -> void:
	var text := PhoneReport.build({"screen_hz": NAN, "current_hz": INF, "fps_measured": NAN, "render_scale": INF})
	assert_true(text.contains("screen " + PhoneReport.NA), text)
	assert_true(text.contains("display now " + PhoneReport.NA), text)
	assert_true(text.contains("measured %s FPS" % PhoneReport.NA), text)
	assert_true(text.contains("render scale " + PhoneReport.NA), text)

func test_thermal_names() -> void:
	assert_eq(PhoneReport.thermal_name(ThermalGuard.UNAVAILABLE), "UNAVAILABLE (-1)")
	assert_eq(PhoneReport.thermal_name(ThermalGuard.NONE), "NONE (0)")
	assert_eq(PhoneReport.thermal_name(ThermalGuard.SEVERE), "SEVERE (3)")
	assert_eq(PhoneReport.thermal_name(ThermalGuard.SHUTDOWN), "SHUTDOWN (6)")
	assert_eq(PhoneReport.thermal_name(42), "42")

func test_collector_returns_every_key_without_errors() -> void:
	var snap := PhoneReport.collect()
	for k: String in PhoneReport.KEYS:
		assert_true(snap.has(k), "snapshot has " + k)
	assert_eq(snap["game_version"], str(ProjectSettings.get_setting("application/config/version")))
	assert_eq(snap["cpu_count"], OS.get_processor_count())
	assert_gt(float(snap["skies_total"]), 0.0, "sky panoramas found")
	assert_eq(snap["skies_loaded"], snap["skies_total"], "every sky loads")
	var text := PhoneReport.build(snap)
	print(text)
	for label: String in PhoneReport.LINES:
		assert_true(text.contains("\n" + label + ": "), label)

func test_gravity_only_with_tilt_on() -> void:
	TiltSteer.gravity_override = func() -> Vector3: return Vector3(1.0, 9.0, 2.0)
	Prefs.set_value("access", "steering", "stick")
	assert_eq(PhoneReport.collect()["gravity"], null, "stick: no gravity reading")
	Prefs.set_value("access", "steering", "tilt")
	assert_eq(PhoneReport.collect()["gravity"], Vector3(1.0, 9.0, 2.0))

func test_no_player_name_or_paths_in_the_report() -> void:
	Prefs.set_value("profile", "name", SECRET_NAME)
	var text := PhoneReport.build(PhoneReport.collect())
	assert_false(text.contains(SECRET_NAME), "no player name")
	assert_false(text.contains("user://"), "no game paths")
	assert_false(text.contains("res://"), "no game paths")
	assert_false(text.contains(OS.get_user_data_dir()), "no file paths")
	assert_false(text.contains(OS.get_environment("HOME")) and not OS.get_environment("HOME").is_empty(), "no home path")
