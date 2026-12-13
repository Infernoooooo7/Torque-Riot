extends TestCase
## M6-01: one UI theme (res://ui/theme.tres) for everything; no per-control theme overrides in the
## game's code or scenes (styles come from the theme's type variations).

const THEME := "res://ui/theme.tres"
## Files allowed to override theme items (none today; add with a reason if ever needed).
const ALLOWLIST: PackedStringArray = []
const VARIATIONS: PackedStringArray = ["TitleLabel", "HeaderLabel", "BannerLabel", "PopupLabel", "DimLabel",
	"SectionLabel", "HudLabel", "HudSmall", "HudTimer", "HudStatus", "HudWeapon", "CaptionLabel",
	"PrimaryButton", "SmallButton", "CardPanel", "Backdrop", "Scrim"]

func test_project_uses_the_theme() -> void:
	assert_eq(ProjectSettings.get_setting("gui/theme/custom"), THEME)
	var t: Theme = load(THEME)
	assert_true(t != null, "theme loads")
	assert_true(t.default_font != null and t.default_font.resource_path.contains("Barlow"), "Barlow UI font")
	assert_true(t.get_font("font", "TitleLabel").resource_path.contains("SairaStencil"), "Saira display font")

func test_theme_has_every_variation_used() -> void:
	var t: Theme = load(THEME)
	for v in VARIATIONS:
		assert_eq(t.get_type_variation_base(v) != &"", true, v)
	# Every variation named in code (theme_type_variation = "X" or a UiKit variation argument) exists.
	var res := [RegEx.create_from_string("theme_type_variation = \"(\\w+)\""),
		RegEx.create_from_string(", \"([A-Z]\\w*(?:Label|Button|Panel|Small|Timer|Status|Weapon))\"\\)")]
	var seen := 0
	for path in _files("res://src", ".gd"):
		var text := FileAccess.get_file_as_string(path)
		for re: RegEx in res:
			for m in re.search_all(text):
				seen += 1
				assert_true(t.get_type_variation_base(m.get_string(1)) != &"", "%s uses %s" % [path, m.get_string(1)])
	assert_gt(float(seen), 20.0, "variations found in code")

func test_no_theme_overrides_outside_allowlist() -> void:
	var offenders: PackedStringArray = []
	for path in _files("res://src", ".gd") + _files("res://src", ".tscn"):
		if ALLOWLIST.has(path):
			continue
		var text := FileAccess.get_file_as_string(path)
		if text.contains("add_theme_") or text.contains("theme_override_"):
			offenders.append(path)
	assert_eq(offenders, PackedStringArray(), "theme overrides found")

func test_touch_targets_at_least_48dp() -> void:
	assert_true(UiKit.BUTTON_MIN.y >= 48.0 and UiKit.ROW_MIN_H >= 48.0)

func _files(dir: String, ext: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(ext):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		out.append_array(_files(dir.path_join(sub), ext))
	return out
