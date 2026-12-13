extends TestCase
## M0-08 / M2-16: Android export preset with arm64 and LAN permissions.

const PERMISSIONS: PackedStringArray = ["internet", "access_network_state", "access_wifi_state",
	"change_wifi_multicast_state", "vibrate"]

func _android_section(cfg: ConfigFile) -> String:
	for section in cfg.get_sections():
		if section.begins_with("preset.") and not section.ends_with(".options") \
				and cfg.get_value(section, "platform", "") == "Android":
			return section
	return ""

func test_android_preset_exists() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var section := _android_section(cfg)
	assert_false(section.is_empty(), "no Android preset")
	assert_eq(cfg.get_value(section, "name", ""), "Android")

func test_android_permissions_and_arch() -> void:
	var cfg := ConfigFile.new()
	cfg.load("res://export_presets.cfg")
	var opts := _android_section(cfg) + ".options"
	for p in PERMISSIONS:
		assert_eq(cfg.get_value(opts, "permissions/" + p, false), true, p)
	assert_eq(cfg.get_value(opts, "architectures/arm64-v8a", false), true, "arm64")
	assert_eq(cfg.get_value(opts, "package/unique_name", ""), "com.torqueriot.game")

## Exported builds (Godot 4.7.2) came back with empty PackedStringArray / PackedColorArray resource
## properties (found in M6: the garage lists were empty in the server build and APK while the editor
## loaded them fine). Data resources use typed Arrays for these instead.
func test_no_packed_string_or_color_array_exports() -> void:
	var re := RegEx.create_from_string("@export var \\w+: Packed(String|Color)Array")
	var offenders: PackedStringArray = []
	for path in _gd_files("res://src"):
		if re.search(FileAccess.get_file_as_string(path)) != null:
			offenders.append(path)
	assert_eq(offenders, PackedStringArray())

func test_linux_server_preset_for_lan_tests() -> void:
	var cfg := ConfigFile.new()
	cfg.load("res://export_presets.cfg")
	var found := false
	for section in cfg.get_sections():
		if cfg.get_value(section, "name", "") == "Linux Server":
			found = true
			assert_eq(cfg.get_value(section, "platform", ""), "Linux")
	assert_true(found, "Linux Server preset")

func _gd_files(dir: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var d := DirAccess.open(dir)
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		out.append_array(_gd_files(dir.path_join(sub)))
	return out
