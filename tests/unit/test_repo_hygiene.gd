extends TestCase
## M0-07: tracking files, CLAUDE.md size, .gitignore rules, features.json schema.

const REQUIRED_FILES: PackedStringArray = ["res://CLAUDE.md", "res://SPEC.md", "res://DECISIONS.md",
	"res://features.json", "res://claude-progress.md", "res://MANUAL_TESTS.md", "res://CREDITS.md"]
const FEATURE_KEYS: PackedStringArray = ["id", "milestone", "description", "acceptance", "test", "verify", "passes", "evidence"]

func test_tracking_files_exist() -> void:
	for f in REQUIRED_FILES:
		assert_true(FileAccess.file_exists(f), f)

func test_claude_md_short() -> void:
	var lines := FileAccess.get_file_as_string("res://CLAUDE.md").split("\n")
	assert_lt(lines.size(), 60.0, "CLAUDE.md must stay under 60 lines")

func test_gitignore_rules() -> void:
	var gi := FileAccess.get_file_as_string("res://.gitignore")
	for rule in ["tools/godot/", "builds/", "assets/raw/", ".godot/"]:
		assert_true(gi.contains(rule), rule)

func test_features_schema() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://features.json"))
	assert_true(data is Array, "features.json must be an array")
	if not data is Array:
		return
	var ids: Dictionary = {}
	for e: Dictionary in data:
		for k in FEATURE_KEYS:
			assert_true(e.has(k), "%s missing %s" % [e.get("id", "?"), k])
		var id := str(e.get("id"))
		assert_false(ids.has(id), "duplicate id " + id)
		ids[id] = true
		var passes: Variant = e.get("passes")
		assert_true(passes is bool or passes == "needs_manual_check", id + " passes value")
		assert_true(e.get("verify") in ["auto", "manual"], id + " verify value")
		if passes is bool and passes:
			assert_false(str(e.get("evidence")).is_empty(), id + " passes:true needs evidence")
		if e.get("verify") == "auto":
			assert_ne(passes, "needs_manual_check", id + " auto feature cannot be needs_manual_check")

func test_art_and_ui_docs() -> void:
	var art := FileAccess.get_file_as_string("res://docs/ART_DIRECTION.md")
	for section in ["Palette", "Materials", "Lighting rules", "VFX language"]:
		assert_true(art.contains(section), "ART_DIRECTION: " + section)
	var ui := FileAccess.get_file_as_string("res://docs/UI_STYLE.md")
	for section in ["Type", "Colour tokens", "Spacing", "Motion", "Sound"]:
		assert_true(ui.contains(section), "UI_STYLE: " + section)

func test_mobile_renderer_audit_recorded() -> void:
	var d := FileAccess.get_file_as_string("res://DECISIONS.md")
	assert_true(d.contains("Mobile renderer audit"))
	for effect in ["SSAO", "SSR", "SSIL", "SDFGI", "Volumetric fog"]:
		assert_true(d.contains(effect), effect)

## M6-10: README covers how to play, host, join and installing the APK; the LAN guide covers the
## hotspot, client isolation, finding IPs and the Windows firewall.
func test_player_docs_cover_essentials() -> void:
	var readme := FileAccess.get_file_as_string("res://README.md").to_lower()
	for k in ["## install the apk", "## how to play", "host a game", "join by ip", "hotspot", "touch layout"]:
		assert_true(readme.contains(k), "README: " + k)
	var lan := FileAccess.get_file_as_string("res://docs/LAN_TROUBLESHOOTING.md").to_lower()
	for k in ["hotspot", "client isolation", "find your ip", "ipconfig", "windows firewall", "47800"]:
		assert_true(lan.contains(k), "LAN guide: " + k)
