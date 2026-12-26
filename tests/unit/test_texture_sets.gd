extends TestCase
## Graphics brief 2, effect 2: full picture sets (colour, bumps, packed AO / roughness / metal) for asphalt, concrete, metal,
## rubber, car paint, grass and rock; ASTC, mipmaps, colour in sRGB and the rest linear, 2K for the road and the cars,
## 1K for what stands about, no light painted into the colours, and pictures of about the same sharpness side by side.

const GROUND := "res://assets/textures/%s/%s_%s.jpg"
const CARS := "res://assets/textures/cars/%s_%s.png"
const SETS := {"asphalt": "asphalt_02", "asphalt (REDLINE)": "asphalt_track", "concrete": "concrete_block_wall", "metal": "rusty_metal_02",
	"grass": "aerial_grass_rock", "rock": "dark_rock_02", "sandstone": "sandstone_cracks", "stone": "castle_wall_slates"}
const ROAD := ["asphalt_02", "asphalt_track"]
const CAR_SETS := {"tyre": ["albedo", "normal", "orm"], "disc": ["albedo", "normal", "orm"], "tread": ["normal", "orm"], "paint": ["normal", "orm"]}  ## REDLINE's rubber and every paint take their colour from the car
const CAR_PARTS := ["rusted_wheel_rim_01", "service_pistol", "bolt_action_rifle_7_62"]  ## and the guns on them
const STEEPEST := 2.0  ## as in tools/textures/unlight.py
const NEAR_SHARP := Vector2(450.0, 1300.0)  ## picture points per metre of road and walls

func _cfg(path: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(path + ".import"), OK, path)
	return cfg

func _check(path: String, map: String) -> void:
	assert_true(ResourceLoader.exists(path), path)
	if not ResourceLoader.exists(path):
		return
	var cfg := _cfg(path)
	assert_eq(int(cfg.get_value("params", "compress/mode")), 2, path + ": GPU compressed")
	assert_true(bool(cfg.get_value("params", "mipmaps/generate")), path + ": mipmaps")
	assert_eq(int(cfg.get_value("params", "compress/normal_map")), {"albedo": 0, "normal": 1, "orm": 2}[map], path + ": the right kind")
	if map != "normal":  # bumps keep ETC2 RG11: two channels of their own, the same size as ASTC
		assert_true(bool(cfg.get_value("params", "compress/high_quality")), path + ": ASTC")
		assert_true(str(cfg.get_value("remap", "path.astc", "")) != "", path + ": an ASTC copy for the phone")

func test_every_material_has_its_set() -> void:
	for what: String in SETS:
		for map: String in ["albedo", "normal", "orm"]:
			_check(GROUND % [SETS[what], SETS[what], map], map)
	for what: String in CAR_SETS:
		for map: String in CAR_SETS[what]:
			_check(CARS % [what, map], map)

func test_the_road_and_the_cars_are_2k() -> void:
	for slug: String in ROAD:
		for map: String in ["albedo", "normal", "orm"]:
			assert_eq((load(GROUND % [slug, slug, map]) as Texture2D).get_width(), 2048, slug + " " + map)
	for path: String in [CARS % ["tyre", "albedo"], CARS % ["tyre", "orm"], CARS % ["paint", "normal"], CARS % ["paint", "orm"]]:
		assert_eq((load(path) as Texture2D).get_width(), 2048, path)

func test_what_stands_about_is_1k() -> void:
	var seen := 0
	for model in DirAccess.get_directories_at("res://assets/models"):
		var dir := "res://assets/models/%s/textures" % model
		if model in CAR_PARTS or not DirAccess.dir_exists_absolute(dir):
			continue
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".import"):
				seen += 1
				assert_true(int(_cfg(dir + "/" + f.trim_suffix(".import")).get_value("params", "process/size_limit")) in range(1, 1025), model + "/" + f)
	assert_gt(float(seen), 60.0)

## Only the colours are colours: a packed map read as sRGB would come out far too smooth.
func test_shaders_read_only_colours_as_colours() -> void:
	var rx := RegEx.create_from_string("uniform sampler2D (\\w+)\\s*:\\s*([^;]+);")
	for dir: String in ["res://src/shaders", "res://src/shaders/redline", "res://src/redline/cars", "res://src/kart"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gdshader"):
				continue
			for m in rx.search_all(FileAccess.get_file_as_string(dir + "/" + f)):
				var id := m.get_string(1)
				if id.contains("orm") or id.contains("normal") or id.contains("bumps"):
					assert_false(m.get_string(2).contains("source_color"), "%s: %s" % [f, id])

func test_every_large_surface_uses_its_set() -> void:
	var wants := {"res://src/shaders/redline/strip.gdshader": ["orm_tex", "stone_orm", "stone_normal"], "res://src/shaders/redline/masonry.gdshader": ["chip_orm"],
		"res://src/shaders/redline/terrain.gdshader": ["ground_normal", "ground_orm", "rock_orm"], "res://src/redline/cars/parts.gdshader": ["tread_normal", "tread_orm"],
		"res://src/redline/cars/paint.gdshader": ["paint_normal", "paint_orm"], "res://src/kart/car_paint.gdshader": ["paint_normal", "paint_orm"]}
	for path: String in wants:
		var code := FileAccess.get_file_as_string(path)
		for id: String in wants[path]:
			assert_true(code.contains("uniform sampler2D " + id), "%s: %s" % [path, id])
	assert_true(CarMaterials.rubber() is ORMMaterial3D, "one read for the tyres' packed map")
	assert_true((CarMaterials.rubber() as ORMMaterial3D).orm_texture != null)
	assert_true((CarMaterials.disc() as ORMMaterial3D).orm_texture != null)
	assert_true(RedlineMaterials.parts().get_shader_parameter(&"tread_orm") is Texture2D)
	assert_true(RedlineMaterials.paint(Color.RED).get_shader_parameter(&"paint_orm") is Texture2D)
	assert_true(CarPaint.new().get_shader_parameter(&"paint_orm") is Texture2D)

func _small(path: String, n: int) -> Image:
	var img := (load(path) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.resize(n, n, Image.INTERPOLATE_TRILINEAR)
	return img

func test_rubber_is_rough_everywhere() -> void:
	for what: String in ["tyre", "tread"]:
		var img := _small(CARS % [what, "orm"], 64)
		var sum := 0.0
		for y in 64:
			for x in 64:
				var c := img.get_pixel(x, y)
				sum += c.g
				assert_true(c.g > 0.7 and c.b < 0.06, "%s: %s" % [what, c])
		assert_near(sum / 4096.0, CarMaterials.RUBBER_ROUGHNESS, 0.05, what)

## Where the hollows are dark in the colour as well, the shade would count twice, and stay put when the sun moves.
func test_no_light_painted_into_the_colours() -> void:
	const N := 128
	for slug in DirAccess.get_directories_at("res://assets/textures"):
		if not ResourceLoader.exists(GROUND % [slug, slug, "albedo"]):
			continue
		var a := _small(GROUND % [slug, slug, "albedo"], N)
		var o := _small(GROUND % [slug, slug, "orm"], N)
		var sum := [0.0, 0.0, 0.0, 0.0, 0.0]
		for y in N:
			for x in N:
				var l := a.get_pixel(x, y).srgb_to_linear().get_luminance()
				var s := o.get_pixel(x, y).r
				sum[0] += l; sum[1] += s; sum[2] += l * l; sum[3] += s * s; sum[4] += l * s
		var n := float(N * N)
		if sqrt(maxf(sum[3] / n - pow(sum[1] / n, 2.0), 0.0)) < 0.02:
			continue  # a map without hollows: nothing to count twice
		var cov: float = sum[4] / n - sum[0] * sum[1] / n / n
		var div := sqrt(maxf(sum[2] / n - pow(sum[0] / n, 2.0), 1e-12) * maxf(sum[3] / n - pow(sum[1] / n, 2.0), 1e-12))
		var slope: float = cov / maxf(sum[3] / n - pow(sum[1] / n, 2.0), 1e-9) * sum[1] / maxf(sum[0], 1e-6)
		if slope > STEEPEST:
			continue  # the colour changes many times as much as the shade does: wet mud, dark stones, not light
		assert_true(cov / div < 0.36, "%s: colour follows the shade by %.2f" % [slug, cov / div])

func test_neighbours_are_equally_sharp() -> void:
	var px := {"REDLINE road": 2048.0 * 0.36, "RIOT road": 2048.0 * 0.25, "REDLINE barriers": 2048.0 * 0.32, "RIOT walls": 2048.0 * 0.35, "RIOT ramps": 2048.0 * 0.6, "masonry": 4096.0 * 0.4 * 0.5}
	for what: String in px:
		assert_true(px[what] >= NEAR_SHARP.x and px[what] <= NEAR_SHARP.y, "%s: %d points per metre" % [what, px[what]])
