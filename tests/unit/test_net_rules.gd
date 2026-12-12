extends TestCase
## M2-17: no MultiplayerSynchronizer drives kart transforms.

func test_no_synchronizer_in_kart_or_match_code() -> void:
	var hits: PackedStringArray = []
	for path in ["res://src/kart", "res://src/net", "res://src/autoload"]:
		_scan(path, hits)
	assert_eq(hits.size(), 0, "MultiplayerSynchronizer used in: " + ", ".join(hits))

func _scan(dir_path: String, out: PackedStringArray) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_scan(dir_path.path_join(sub), out)
	for f in dir.get_files():
		if f.ends_with(".gd") or f.ends_with(".tscn"):
			if FileAccess.get_file_as_string(dir_path.path_join(f)).contains("MultiplayerSynchronizer"):
				out.append(f)
