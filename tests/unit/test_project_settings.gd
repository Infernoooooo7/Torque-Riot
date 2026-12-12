extends TestCase
## M0-02 / M1-02: core project settings.

func test_mobile_renderer() -> void:
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"), "mobile")

func test_jolt_physics() -> void:
	assert_eq(ProjectSettings.get_setting("physics/3d/physics_engine"), "Jolt Physics")

func test_physics_tick_60() -> void:
	assert_eq(Engine.physics_ticks_per_second, 60)

func test_etc2_astc_import() -> void:
	assert_true(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc"))

func test_landscape_sensor_orientation() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/handheld/orientation"), 6)
