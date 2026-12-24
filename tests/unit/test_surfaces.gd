extends TestCase
## Graphics brief, effect 2: roughness the brief's way, one packed AO / roughness / metal texture per surface,
## all of it adjustable in data/surfaces.tres.

const TEX := "res://assets/textures/%s/%s_1k_%s.jpg"
const EPS := 0.0005  ## Vector2 holds single precision
const GROUND := ["res://src/shaders/redline/road.gdshader", "res://src/shaders/redline/yard.gdshader", "res://src/shaders/race_road.gdshader"]

func after_each() -> void:
	GraphicsSettings.overrides.clear()
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()

func _slugs() -> PackedStringArray:
	var out: PackedStringArray = []
	for slug in DirAccess.get_directories_at("res://assets/textures"):
		if ResourceLoader.exists(TEX % [slug, slug, "albedo"]) or ResourceLoader.exists(TEX % [slug, slug, "normal"]):
			out.append(slug)
	return out

func test_values_are_the_briefs() -> void:
	var v := SurfaceValues.shared()
	assert_true(v.coat_rough.x >= 0.05 - EPS and v.coat_rough.y <= 0.15 + EPS, "clear coat 0.05-0.15")
	assert_true(v.puddle_rough >= 0.1 and v.wet_rough <= 0.3 and v.puddle_rough < v.wet_rough, "wet road 0.1-0.3")
	assert_true(v.dry_asphalt.x >= 0.8 - EPS and v.dry_asphalt.y <= 0.95 + EPS, "dry asphalt 0.8-0.95")
	assert_near(float(RedlineMaterials.LOOKS["tyre"][2]), 0.9, 0.001, "rubber")
	assert_near(CarMaterials.RUBBER_ROUGHNESS, 0.9, 0.001, "rubber")
	assert_near(CarMaterials.rubber().metallic_specular, float(RedlineMaterials.LOOKS["tyre"][3]), 0.001, "rubber has the same dull sheen in both games")
	for part: String in ["rim", "disc"]:
		var r := float(RedlineMaterials.LOOKS[part][2])
		assert_true(r >= 0.3 and r <= 0.5, "%s: metal 0.3-0.5" % part)

## Nothing real is blacker than soot: under 2 % of the light no lamp or sky could show a tyre's grooves.
func test_black_rubber_and_plastic_still_catch_light() -> void:
	var shares := {"tyre": [0.03, 0.06], "trim": [0.018, 0.04]}
	for part: String in shares:
		var share := (RedlineMaterials.LOOKS[part][0] as Color).srgb_to_linear().get_luminance()
		assert_true(share >= shares[part][0] and share <= shares[part][1], "%s reflects %.1f %%" % [part, share * 100.0])
	var img := (CarMaterials.rubber().albedo_texture as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var sum := 0.0
	for k in 400:
		sum += img.get_pixel((k * 37) % img.get_width(), (k * 101) % img.get_height()).srgb_to_linear().get_luminance()
	var tint := CarMaterials.rubber().albedo_color.srgb_to_linear().get_luminance()
	assert_true(sum / 400.0 * tint >= 0.02, "RIOT's tyres reflect %.1f %%" % (sum / 4.0 * tint))

func test_glossy_paint_stays_in_the_clear_coat_range() -> void:
	var v := SurfaceValues.shared()
	for r: float in [0.05, 0.12]:
		assert_true(r >= v.coat_rough.x - EPS and r <= v.coat_rough.y + EPS)
	for f in Prefs.GARAGE.lacquer_rough.size():
		var name_: String = Prefs.GARAGE.finish_names[f]
		if name_ != "Matte":
			assert_true(Prefs.GARAGE.lacquer_rough[f] <= v.coat_rough.y + EPS, name_)

func test_every_surface_has_one_packed_linear_map() -> void:
	assert_gt(float(_slugs().size()), 15.0)
	for slug in _slugs():
		var path := TEX % [slug, slug, "orm"]
		assert_true(ResourceLoader.exists(path), slug)
		var cfg := ConfigFile.new()
		assert_eq(cfg.load(path + ".import"), OK, slug)
		assert_eq(int(cfg.get_value("params", "compress/normal_map", 0)), 2, slug + ": never taken for a normal map")
		assert_true(bool(cfg.get_value("params", "mipmaps/generate")), slug + ": mipmaps")
		assert_eq(int(cfg.get_value("params", "roughness/mode")), 3, slug + ": bumps too fine to see turn into roughness, so nothing sparkles")

func test_shaders_read_the_packed_map_once() -> void:
	for path: String in GROUND + ["res://src/shaders/surface.gdshader"]:
		var code := FileAccess.get_file_as_string(path)
		assert_true(code.contains("orm_tex"), path)
		assert_false(code.contains("rough_tex") or code.contains("ao_tex"), path + ": no second read")
	for path: String in GROUND:
		var code := FileAccess.get_file_as_string(path)
		assert_true(code.contains("surf_road"), path + ": values from data/surfaces.tres")
		assert_false(code.contains("orm_tex : source_color"), path + ": linear")

func test_low_goes_without_and_medium_has_it() -> void:
	assert_false(GraphicsSettings.PRESETS.find("LOW").surface_maps)
	for p: String in ["MEDIUM", "HIGH", "ULTRA"]:
		assert_true(GraphicsSettings.PRESETS.find(p).surface_maps, p)
	GraphicsSettings.set_override("surface_maps", false)
	assert_eq(SurfaceValues.sent.x, 0.0)
	assert_eq(SurfaceValues.sent.y, 0.0, "no smudges either")
	GraphicsSettings.set_override("surface_maps", true)
	assert_eq(SurfaceValues.sent.x, 1.0)
	assert_gt(SurfaceValues.sent.y, 0.0)

func test_paint_can_be_smudged_from_the_start() -> void:
	var m := RedlineMaterials.paint(Color.RED)
	assert_true(m.get_shader_parameter(&"wear_noise") is Texture2D)
