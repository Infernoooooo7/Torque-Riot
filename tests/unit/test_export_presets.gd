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
