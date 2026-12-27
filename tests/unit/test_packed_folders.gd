extends TestCase
## 2.18.1 (owner: "Riot still crashes the game, as soon as i click on it"): inside the finished APK a resource
## `x.tres` lies as `x.tres.remap`. DirAccess shows that name, so a list of the *.tres in a folder came out empty on
## the phone only: no cups in Race, and the Daily Challenge drew its race from nothing, which closed the game.
## ResourceLoader.list_directory() gives the names the game knows, packed or not. scripts/check_release.sh runs the real thing.

const LISTS := ["DirAccess.get_files_at(\"res://", "DirAccess.get_directories_at(\"res://", "DirAccess.open(\"res://", "FileAccess.file_exists(\"res://"]

func test_no_folder_of_the_game_is_listed_by_file() -> void:
	for f in _scripts("res://src"):
		var text := FileAccess.get_file_as_string(f)
		for call: String in LISTS:
			assert_false(text.contains(call), "%s: %s…) finds nothing in the APK: use ResourceLoader" % [f, call])

func test_every_cup_and_track_is_found() -> void:
	assert_eq(RaceMode.cups().size(), _count("res://data/cups"))
	assert_eq(RaceMode.track_ids().size(), _count("res://data/tracks"))
	assert_true(RaceMode.track_ids().has(RaceMode.DEFAULT_TRACK))
	for id in RaceMode.track_ids():
		assert_true(load("res://data/tracks/%s.tres" % id) is TrackDef, id)

func test_the_daily_race_has_races_to_draw_from() -> void:
	assert_gt(DailyChallenge.pool().size(), 0)

func _count(folder: String) -> int:
	return Array(DirAccess.get_files_at(folder)).filter(func(f: String) -> bool: return f.ends_with(".tres")).size()

func _scripts(folder: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for d in DirAccess.get_directories_at(folder):
		out.append_array(_scripts(folder.path_join(d)))
	for f in DirAccess.get_files_at(folder):
		if f.ends_with(".gd"):
			out.append(folder.path_join(f))
	return out
