extends TestCase
## M0-02 / M1-02: core project settings.

func test_mobile_renderer() -> void:
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"), "mobile")

func test_jolt_physics() -> void:
	assert_eq(ProjectSettings.get_setting("physics/3d/physics_engine"), "Jolt Physics")

func test_physics_tick_60() -> void:
	assert_eq(Engine.physics_ticks_per_second, 60)
	# 60 is also Godot's default; require it to be pinned explicitly in project.godot.
	assert_true(FileAccess.get_file_as_string("res://project.godot").contains("common/physics_ticks_per_second=60"))

func test_etc2_astc_import() -> void:
	assert_true(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc"))

func test_landscape_sensor_orientation() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/handheld/orientation"),
		DisplayServer.SCREEN_SENSOR_LANDSCAPE)

## TILT-STEERING: Android only delivers gravity/accelerometer readings when these are enabled.
func test_tilt_sensors_enabled() -> void:
	assert_true(ProjectSettings.get_setting("input_devices/sensors/enable_accelerometer"))
	assert_true(ProjectSettings.get_setting("input_devices/sensors/enable_gravity"))
