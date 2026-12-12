extends TestCase
## M0-04: every file under assets/ must have a valid ledger entry.

const FIX := "user://lc_fixture"

func before_each() -> void:
	_rm_rf(FIX)
	DirAccess.make_dir_recursive_absolute(FIX + "/assets/textures/metal")
	DirAccess.make_dir_recursive_absolute(FIX + "/assets/raw")

func after_each() -> void:
	_rm_rf(FIX)

func test_repo_ledger_clean() -> void:
	var problems := LicenseCheck.find_problems("res://assets", "res://assets/licenses.json")
	assert_eq(problems.size(), 0, "; ".join(problems))

func test_unledgered_file_fails() -> void:
	_write(FIX + "/assets/textures/stray.png", "x")
	_write_ledger([])
	var problems := LicenseCheck.find_problems(FIX + "/assets", FIX + "/assets/licenses.json")
	assert_eq(problems.size(), 1)
	assert_true(problems.size() == 1 and problems[0].contains("assets/textures/stray.png"), str(problems))

func test_ledgered_file_and_directory_entry_pass() -> void:
	_write(FIX + "/assets/textures/a.png", "x")
	_write(FIX + "/assets/textures/metal/m_albedo.jpg", "x")
	_write(FIX + "/assets/textures/metal/m_normal.jpg", "x")
	_write_ledger([_entry("assets/textures/a.png", "CC0-1.0"), _entry("assets/textures/metal/", "CC0-1.0")])
	var problems := LicenseCheck.find_problems(FIX + "/assets", FIX + "/assets/licenses.json")
	assert_eq(problems.size(), 0, "; ".join(problems))

func test_stale_entry_fails() -> void:
	_write_ledger([_entry("assets/textures/gone.png", "CC0-1.0")])
	var problems := LicenseCheck.find_problems(FIX + "/assets", FIX + "/assets/licenses.json")
	assert_eq(problems.size(), 1)
	assert_true(problems.size() == 1 and problems[0].contains("gone.png"), str(problems))

func test_nc_license_fails() -> void:
	_write(FIX + "/assets/textures/a.png", "x")
	_write_ledger([_entry("assets/textures/a.png", "CC-BY-NC-4.0")])
	var problems := LicenseCheck.find_problems(FIX + "/assets", FIX + "/assets/licenses.json")
	assert_eq(problems.size(), 1, str(problems))

func test_unknown_license_and_missing_keys_fail() -> void:
	_write(FIX + "/assets/textures/a.png", "x")
	_write(FIX + "/assets/textures/b.png", "x")
	var bad := _entry("assets/textures/b.png", "CC0-1.0")
	bad.erase("author")
	_write_ledger([_entry("assets/textures/a.png", "who-knows"), bad])
	var problems := LicenseCheck.find_problems(FIX + "/assets", FIX + "/assets/licenses.json")
	assert_eq(problems.size(), 2, str(problems))

func test_royalty_free_needs_terms() -> void:
	_write(FIX + "/assets/textures/a.png", "x")
	_write_ledger([_entry("assets/textures/a.png", "royalty-free")])
	assert_eq(LicenseCheck.find_problems(FIX + "/assets", FIX + "/assets/licenses.json").size(), 1)

func test_sidecars_and_raw_ignored() -> void:
	_write(FIX + "/assets/textures/a.png", "x")
	_write(FIX + "/assets/textures/a.png.import", "x")
	_write(FIX + "/assets/textures/a.gd.uid", "x")
	_write(FIX + "/assets/textures/a.gd", "x")
	_write(FIX + "/assets/raw/pack.zip", "x")
	_write(FIX + "/assets/manifest.json", "{}")
	_write_ledger([_entry("assets/textures/a.png", "CC0-1.0"), _entry("assets/textures/a.gd", "MIT")])
	var problems := LicenseCheck.find_problems(FIX + "/assets", FIX + "/assets/licenses.json")
	assert_eq(problems.size(), 0, "; ".join(problems))

func test_nested_manifest_and_ledger_names_not_ignored() -> void:
	_write(FIX + "/assets/textures/metal/manifest.json", "{}")
	_write(FIX + "/assets/models/licenses.json", "{}")
	_write_ledger([])
	assert_eq(LicenseCheck.find_problems(FIX + "/assets", FIX + "/assets/licenses.json").size(), 2)

func test_orphan_sidecars_not_ignored() -> void:
	_write(FIX + "/assets/models/model.import", "x")
	_write(FIX + "/assets/audio/foo.ogg.uid", "x")
	_write_ledger([])
	assert_eq(LicenseCheck.find_problems(FIX + "/assets", FIX + "/assets/licenses.json").size(), 2)

func test_malformed_and_duplicate_entries_fail() -> void:
	_write(FIX + "/assets/textures/a.png", "x")
	_write(FIX + "/assets/licenses.json", JSON.stringify({"entries": ["oops",
		_entry("assets/textures/a.png", "CC0-1.0"), _entry("assets/textures/a.png", "CC0-1.0")]}))
	var problems := LicenseCheck.find_problems(FIX + "/assets", FIX + "/assets/licenses.json")
	assert_eq(problems.size(), 2, str(problems))

func test_missing_ledger_fails() -> void:
	var problems := LicenseCheck.find_problems(FIX + "/assets", FIX + "/assets/licenses.json")
	assert_gt(problems.size(), 0)

func _entry(path: String, license: String) -> Dictionary:
	return {"path": path, "name": path.get_file(), "source": "test", "url": "https://example.invalid",
		"author": "Tester", "license": license, "date_fetched": "2026-12-12", "modifications": "none"}

func _write_ledger(entries: Array) -> void:
	_write(FIX + "/assets/licenses.json", JSON.stringify({"entries": entries}))

func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func _rm_rf(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_rm_rf(path.path_join(sub))
	for f in dir.get_files():
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)
