extends TestCase
## Graphics brief, effect 3: normal maps the right way round, at a sane strength, with a fine layer near the car.

const GROUND := ["res://src/shaders/redline/road.gdshader", "res://src/shaders/redline/yard.gdshader",
	"res://src/shaders/race_road.gdshader", "res://src/shaders/wet_asphalt.gdshader"]

func after_each() -> void:
	GraphicsSettings.overrides.clear()
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func test_ground_relief_lies_the_way_its_picture_does() -> void:
	# The picture is laid by the compass; lit along the road's own direction the bumps were wrong on every bend.
	for path: String in GROUND:
		var code := FileAccess.get_file_as_string(path)
		assert_false(code.contains("NORMAL_MAP"), path + ": the mesh's tangents run along the road, the picture doesn't")
		assert_true(code.contains("ground_normal("), path)

func test_strengths_and_reach_are_the_briefs() -> void:
	var v := SurfaceValues.shared()
	for s: float in [v.relief, v.fine_relief, CarMaterials.TREAD_DEPTH]:
		assert_true(s >= 0.5 and s <= 1.0, str(s))
	assert_true(v.fine_until <= 15.0, "asphalt's fine layer is gone by 15 m")
	assert_false(FileAccess.get_file_as_string(GROUND[0]).contains("RELIEF = 1.7"))

func test_every_normal_map_is_imported_as_one() -> void:
	var seen := 0
	for slug in DirAccess.get_directories_at("res://assets/textures"):
		for f in DirAccess.get_files_at("res://assets/textures/" + slug):
			if f.ends_with("normal.jpg.import") or f.ends_with("normal.png.import"):
				var cfg := ConfigFile.new()
				cfg.load("res://assets/textures/%s/%s" % [slug, f])
				assert_eq(int(cfg.get_value("params", "compress/mode")), 2, f + ": compressed for the phone")
				assert_eq(int(cfg.get_value("params", "compress/normal_map")), 1, f + ": linear, two precise channels")
				assert_true(bool(cfg.get_value("params", "mipmaps/generate")), f)
				assert_false(bool(cfg.get_value("params", "process/normal_map_invert_y", false)), f + ": green is up, as Godot wants")
				seen += 1
	assert_gt(float(seen), 18.0)

func test_levels() -> void:
	for step: Array in [["LOW", 1], ["MEDIUM", 2], ["HIGH", 2], ["ULTRA", 2]]:
		assert_eq(GraphicsSettings.PRESETS.find(step[0]).normal_detail, step[1], step[0])
	for step: Array in [[0, false, false], [1, true, false], [2, true, true]]:
		GraphicsSettings.set_override("normal_detail", step[0])
		assert_eq(SurfaceValues.sent_relief.x > 0.0, step[1], "relief at %d" % step[0])
		assert_eq(SurfaceValues.sent_relief.y > 0.0, step[2], "fine layer at %d" % step[0])
		assert_eq(SurfaceValues.sent_relief.w > 0.0, step[2], "lacquer at %d" % step[0])

func test_barriers_have_relief() -> void:
	assert_true(FileAccess.get_file_as_string("res://src/shaders/redline/strip.gdshader").contains("normal_tex"))
