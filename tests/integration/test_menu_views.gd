extends TestCase
## 2.0.1: the 3D cars behind the menus follow the graphics preset instead of drawing at the phone's full
## resolution.

func after_each() -> void:
	GraphicsSettings.overrides.clear()
	GraphicsSettings.apply()

func test_scale_rule() -> void:
	assert_near(GraphicsSettings.menu_scale(1272.0, 1.0), 900.0 / 1272.0, 0.001, "the owner's phone on ULTRA")
	assert_near(GraphicsSettings.menu_scale(1272.0, 0.6), 0.6, 0.001, "LOW stays LOW")
	assert_near(GraphicsSettings.menu_scale(648.0, 1.0), 1.0, 0.001, "small screens are not blurred")

func test_every_menu_car_follows_it() -> void:
	for scene: String in ["res://src/ui/main_menu.tscn", "res://src/ui/garage.tscn", RedlineHub.SCENE]:
		for want: Array in [["LOW", Viewport.MSAA_DISABLED], ["ULTRA", Viewport.MSAA_2X]]:
			var was := GraphicsSettings.preset_name
			GraphicsSettings.preset_name = want[0]
			GraphicsSettings.apply()
			var s: Control = (load(scene) as PackedScene).instantiate()
			add_child(s)
			await get_tree().process_frame
			await get_tree().process_frame
			var views := s.find_children("*", "SubViewport", true, false)
			assert_true(views.size() >= 1, scene)
			for vp: SubViewport in views:
				assert_eq(vp.msaa_3d, want[1], "%s %s smoothing" % [scene, want[0]])
				assert_near(vp.scaling_3d_scale, GraphicsSettings.menu_scale(vp.size.y, GraphicsSettings.current.render_scale), 0.001, "%s %s" % [scene, want[0]])
			s.queue_free()
			await get_tree().process_frame
			GraphicsSettings.preset_name = was
	GraphicsSettings.apply()

func test_a_sharper_low_adapts() -> void:
	var was := GraphicsSettings.preset_name
	GraphicsSettings.preset_name = "LOW"
	GraphicsSettings.overrides.clear()
	GraphicsSettings.apply()
	assert_false(GraphicsSettings.adaptive_active(), "plain LOW is already minimal")
	GraphicsSettings.overrides["render_scale"] = 1.0
	GraphicsSettings.apply()
	assert_true(GraphicsSettings.adaptive_active(), "LOW at full sharpness (the owner's phone report) trades it for frame rate")
	GraphicsSettings.preset_name = was
