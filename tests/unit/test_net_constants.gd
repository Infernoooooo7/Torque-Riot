extends TestCase
## M2-01: ports defined once and used everywhere.

func test_ports() -> void:
	assert_eq(NetConstants.GAME_PORT, 47800)
	assert_eq(NetConstants.DISCOVERY_PORT, 47801)

func test_no_hardcoded_ports_elsewhere() -> void:
	var offenders: PackedStringArray = []
	_scan("res://src", offenders)
	assert_eq(offenders.size(), 0, "port literals outside net_constants.gd: " + ", ".join(offenders))

func _scan(dir_path: String, out: PackedStringArray) -> void:
	var dir := DirAccess.open(dir_path)
	for sub in dir.get_directories():
		_scan(dir_path.path_join(sub), out)
	for f in dir.get_files():
		if not f.ends_with(".gd") or f == "net_constants.gd":
			continue
		var text := FileAccess.get_file_as_string(dir_path.path_join(f))
		for port in ["47800", "47801", "47802"]:
			if text.contains(port):
				out.append(f)
