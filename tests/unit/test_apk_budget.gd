extends TestCase
## APK size budget (data/apk_budget.tres, docs/APK_SIZE.md): checked from the export presets and the
## .import files, without exporting. A new 4K texture, a lost exclude filter or an uncompressed sky
## fails here instead of growing the phone download.

const BUDGET := "res://data/apk_budget.tres"
const PRESETS := "res://export_presets.cfg"
const ASSETS := "res://assets"
const MB := 1000000.0
const RUNTIME_DIRS: PackedStringArray = ["res://src", "res://data", "res://ui"]
const DEV_ROOTS: PackedStringArray = ["res://tests/", "res://tools/", "res://docs/", "res://screenshots/",
	"res://benchmarks/"]

var _budget: ApkBudget

func before_each() -> void:
	_budget = load(BUDGET) as ApkBudget

func test_android_presets_keep_the_exclude_filters() -> void:
	var presets := _presets()
	for name in _budget.android_presets:
		assert_true(presets.has(name), "export preset '%s' exists" % name)
		var filters := _filters(str(presets.get(name, "")))
		for glob in _budget.excluded_globs:
			assert_true(filters.has(glob), "%s excludes %s" % [name, glob])

func test_runtime_code_never_loads_excluded_folders() -> void:
	var hits := PackedStringArray()
	for dir in RUNTIME_DIRS:
		_scan_text(dir, hits)
	assert_eq(hits, PackedStringArray(), "runtime files referencing dev-only folders")

func test_big_texture_groups_keep_their_size_limits() -> void:
	var checked := 0
	for imp in _imports(ASSETS):
		var src := imp.trim_suffix(".import")
		var limit := _budget.limit_for(src)
		if limit <= 0:
			continue
		var tex := load(src) as Texture2D
		assert_true(tex != null, src + " loads")
		if tex == null:
			continue
		checked += 1
		assert_true(maxi(tex.get_width(), tex.get_height()) <= limit,
			"%s imported at %dx%d, limit %d px" % [src, tex.get_width(), tex.get_height(), limit])
	assert_true(checked >= 100, "size rules cover the scanned-model and terrain maps (%d)" % checked)

func test_sky_panoramas_are_compressed_and_full_width() -> void:
	var skies := 0
	for imp in _imports(ASSETS):
		var src := imp.trim_suffix(".import")
		if not src.matchn(_budget.sky_glob):
			continue
		skies += 1
		var cfg := ConfigFile.new()
		assert_eq(cfg.load(imp), OK)
		assert_eq(cfg.get_value("params", "compress/mode", -1), 2, src + ": VRAM compressed")
		assert_eq(cfg.get_value("params", "compress/hdr_compression", -1), 2, src + ": HDR compressed (ASTC HDR)")
		assert_eq(cfg.get_value("params", "process/size_limit", -1), 0, src + ": no size limit")
		var tex := load(src) as Texture2D
		assert_true(tex != null and tex.get_width() >= _budget.sky_min_width, src + " keeps its width")
	assert_true(skies >= 7, "every venue sky checked (%d)" % skies)

func test_shipped_imported_assets_within_budget() -> void:
	var excl := _filters(str(_presets().get(_budget.android_presets[0], "")))
	var total := 0
	for imp in _imports(ASSETS):
		var src := imp.trim_suffix(".import").trim_prefix("res://")
		if _excluded(src, excl):
			continue
		var cfg := ConfigFile.new()
		if cfg.load(imp) != OK:
			continue
		var dest := ""
		for key in ["path.etc2", "path.astc", "path"]:
			if cfg.has_section_key("remap", key):
				dest = str(cfg.get_value("remap", key))
				break
		if dest == "":
			continue
		var f := FileAccess.open(dest, FileAccess.READ)
		if f != null:
			total += f.get_length()
	var mb := total / MB
	print("  shipped imported assets: %.1f MB (budget %.1f)" % [mb, _budget.max_imported_mb])
	assert_true(mb > 0.0, "imported files found (run the import first)")
	assert_true(mb <= _budget.max_imported_mb, "imported assets %.1f MB over budget %.1f MB" % [mb, _budget.max_imported_mb])

# --- helpers ---

## Preset name -> exclude_filter.
func _presets() -> Dictionary:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK)
	var out := {}
	for sec in cfg.get_sections():
		if cfg.has_section_key(sec, "name") and cfg.has_section_key(sec, "exclude_filter"):
			out[str(cfg.get_value(sec, "name"))] = cfg.get_value(sec, "exclude_filter")
	return out

func _filters(s: String) -> PackedStringArray:
	var out := PackedStringArray()
	for part in s.split(","):
		if part.strip_edges() != "":
			out.append(part.strip_edges())
	return out

func _excluded(path: String, filters: PackedStringArray) -> bool:
	for f in filters:
		if path.matchn(f):
			return true
	return false

func _imports(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".import"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_imports(dir.path_join(d)))
	return out

func _scan_text(dir: String, hits: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(dir):
		if not (f.ends_with(".gd") or f.ends_with(".tres") or f.ends_with(".tscn") or f.ends_with(".gdshader")):
			continue
		var text := FileAccess.get_file_as_string(dir.path_join(f))
		for root in DEV_ROOTS:
			if text.contains(root):
				hits.append("%s -> %s" % [dir.path_join(f), root])
	for d in DirAccess.get_directories_at(dir):
		_scan_text(dir.path_join(d), hits)
