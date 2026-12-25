extends TestCase
## Mobile pass (0.10.0): the scanned PBR textures were imported lossless with no mipmaps (they are
## loaded from code, so Godot's "used in 3D" detection never saw them): uncompressed in GPU memory and
## shimmering, bandwidth-heavy at distance on phones. Every texture under assets/textures must import
## GPU-compressed (ETC2/ASTC) with mipmaps; normal maps flagged as normal maps.

func test_scanned_textures_import_compressed_with_mipmaps() -> void:
	var dir := DirAccess.open("res://assets/textures")
	var checked := 0
	for sub in dir.get_directories():
		var d := DirAccess.open("res://assets/textures/" + sub)
		for f in d.get_files():
			if not f.ends_with(".import"):
				continue
			var cfg := ConfigFile.new()
			assert_eq(cfg.load("res://assets/textures/%s/%s" % [sub, f]), OK, f)
			# noise: four unrelated channels, block compression would smear them (tests/integration/test_noise.gd)
			assert_eq(int(cfg.get_value("params", "compress/mode", -1)), 0 if sub == "noise" else 2, f + (": exact" if sub == "noise" else ": VRAM compressed"))
			assert_true(bool(cfg.get_value("params", "mipmaps/generate", false)), f + ": mipmaps")
			if f.contains("_normal."):
				assert_eq(int(cfg.get_value("params", "compress/normal_map", 0)), 1, f + ": normal map")
			checked += 1
	assert_gt(float(checked), 40.0, "checked every texture (%d)" % checked)
