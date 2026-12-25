extends TestCase
## Mobile pass (0.11.4), repacked in 2.14 (graphics brief, effect 2): themed-map materials read AO, roughness and
## metal from one picture instead of up to three, and the Android export leaves the separate files out.

func test_themed_materials_read_one_packed_map() -> void:
	var m := ThemeKit.pbr("snow_02", 0.3)
	assert_true((m.get_shader_parameter(&"orm_tex") as Texture2D).resource_path.ends_with("snow_02_1k_orm.jpg"))
	assert_eq(m.shader.get_shader_uniform_list().filter(func(u: Dictionary) -> bool:
		return u.hint_string == "Texture2D" and u.name != "noise_tex").size(), 3, "colour, relief, packed map: no fourth read of its own")
	assert_true(m.get_shader_parameter(&"noise_tex") == SurfaceValues.NOISE, "and the one noise picture all grounds share (graphics brief, effect 6)")

func test_android_export_leaves_the_separate_maps_out() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	for preset: String in ["preset.0", "preset.1", "preset.2"]:
		if str(cfg.get_value(preset, "platform", "")) != "Android":
			continue
		var out := str(cfg.get_value(preset, "exclude_filter", "")).split(", ")
		for slug in DirAccess.get_directories_at("res://assets/textures"):
			for map: String in ["ao", "roughness"]:
				var file := "assets/textures/%s/%s_1k_%s.jpg" % [slug, slug, map]
				assert_true(Array(out).any(func(p: String) -> bool: return file.match(p)), "%s: %s left out of the APK" % [preset, file])
			var packed := "assets/textures/%s/%s_1k_orm.jpg" % [slug, slug]
			if FileAccess.file_exists("res://" + packed):
				assert_false(Array(out).any(func(p: String) -> bool: return packed.match(p)), packed + " ships")
				var relief := packed.replace("_orm", "_normal")  # 2.14: the circuits' grass asked for one that wasn't there
				assert_false(Array(out).any(func(p: String) -> bool: return relief.match(p)), relief + " ships")

func test_no_player_code_asks_for_a_file_left_out() -> void:
	var todo: PackedStringArray = ["res://src"]
	while not todo.is_empty():
		var dir := todo[todo.size() - 1]
		todo.remove_at(todo.size() - 1)
		for d in DirAccess.get_directories_at(dir):
			todo.append(dir.path_join(d))
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				var code := FileAccess.get_file_as_string(dir.path_join(f))
				assert_false(code.contains('"roughness.jpg"') or code.contains('"ao.jpg"'), dir.path_join(f))
