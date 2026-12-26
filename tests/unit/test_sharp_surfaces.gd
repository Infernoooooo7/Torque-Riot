extends TestCase
## 2.17: the owner lifted the size limit, so what fills the screen ships sharp: grounds and walls at 2K, hillsides (one picture over
## 12-18 m) at 4K, skies at 8K wherever the phone has the format and the graphics level asks for it. Since the second graphics brief (2.18) the road's packed map is 2K too, and
## props are 1K, but for what rides on the cars.

const TEX := "res://assets/textures/%s/%s_%s.jpg"
const WIDE := {"aerial_grass_rock": ["albedo"], "aerial_sand": ["albedo"], "dark_rock_02": ["albedo", "normal"], "sandstone_cracks": ["albedo", "normal"]}
const ROADS := ["asphalt_02", "asphalt_track"]
const ON_CARS := ["rusted_wheel_rim_01", "service_pistol", "bolt_action_rifle_7_62"]
const SKY := "res://assets/hdri/goegap_2k.hdr"

func after_each() -> void:
	GraphicsSettings.overrides.clear()
	GraphicsSettings.set_preset("MEDIUM")

func test_grounds_walls_and_hillsides() -> void:
	var n := 0
	for slug in DirAccess.get_directories_at("res://assets/textures"):
		if not ResourceLoader.exists(TEX % [slug, slug, "orm"]):
			continue
		n += 1
		for map: String in ["albedo", "normal"]:
			var want := 4096 if map in WIDE.get(slug, []) else 2048
			assert_eq((load(TEX % [slug, slug, map]) as Texture2D).get_width(), want, "%s %s" % [slug, map])
		assert_eq((load(TEX % [slug, slug, "orm"]) as Texture2D).get_width(), 2048 if slug in ROADS else 1024, slug + " orm")
	assert_gt(float(n), 15.0)

func test_scanned_props() -> void:
	var n := 0
	for slug in DirAccess.get_directories_at("res://assets/models"):
		var dir := "res://assets/models/%s/textures" % slug
		for f in ResourceLoader.list_directory(dir):
			if f.contains("_diff_") or f.contains("_nor_gl_"):
				n += 1
				assert_eq((load(dir.path_join(f)) as Texture2D).get_width(), 2048 if slug in ON_CARS else 1024, f)
	assert_gt(float(n), 40.0)

func test_the_fine_sky_is_taken_only_where_it_can_be_shown() -> void:
	var fine := SKY.replace("_2k", "_8k")
	assert_eq(RedlineSky.pick(SKY, true, true, true), fine)
	assert_eq(RedlineSky.pick(SKY, false, true, true), SKY, "LOW")
	assert_eq(RedlineSky.pick(SKY, true, false, true), SKY, "a GPU without the format would unpack 270 MB")
	assert_eq(RedlineSky.pick(SKY, true, true, false), SKY, "a copy of the project without the big files")
	assert_eq(RedlineSky.pick("", true, true, true), "")

func test_light_and_reflections_keep_the_same_sky() -> void:
	var m := RedlineSky.material(load("res://data/redline/worlds/red_mesa.tres")) as ShaderMaterial
	assert_true((m.get_shader_parameter("pano") as Texture2D).resource_path.ends_with("_2k.hdr"))
	assert_true(m.get_shader_parameter("pano_fine") is Texture2D)
	var code := m.shader.code
	assert_true(code.contains("AT_CUBEMAP_PASS ? texture(pano,"), "the light is worked out from the small one")

func test_low_goes_without() -> void:
	var set_: GraphicsPresetSet = load("res://data/graphics_presets.tres")
	assert_false(set_.find("LOW").fine_sky)
	for id: String in ["MEDIUM", "HIGH", "ULTRA", "RTX UNLOCKED"]:
		assert_true(set_.find(id).fine_sky, id)

func test_the_big_skies_import_like_the_small_ones() -> void:
	for f in DirAccess.get_files_at("res://assets/hdri"):
		if f.ends_with("_8k.hdr.import"):
			var a := ConfigFile.new()
			var b := ConfigFile.new()
			a.load("res://assets/hdri/" + f)
			b.load("res://assets/hdri/" + f.replace("_8k", "_2k"))
			for k in b.get_section_keys("params"):
				assert_eq(a.get_value("params", k), b.get_value("params", k), "%s %s" % [f, k])
