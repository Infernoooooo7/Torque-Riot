extends Node
## Headless test runner. Args (after --): --filter=substr --dir=res://tests --timeout=30
## Prints PASS/FAIL lines and a SUMMARY; exit code 1 on any failure or when no test ran.

const DEFAULT_DIR := "res://tests"
const FIXTURES_DIR := "res://tests/fixtures"
const TEST_PREFS := "user://test_prefs.cfg"
const NON_TEST_DIRS: PackedStringArray = ["framework", "helpers"]

var _passed: int = 0
var _failed: int = 0
var _capture := ErrorCapture.new()

func _ready() -> void:
	OS.add_logger(_capture)
	# Tests never read or write the player's real preferences: start from defaults in a scratch file.
	Prefs.save_path = TEST_PREFS
	DirAccess.remove_absolute(TEST_PREFS)
	RedlineProfile.use_paths("user://test_redline.cfg", "user://test_redline_owner.cfg")
	RedlineAdmin.path = "user://test_redline_login.cfg"
	for f: String in ["user://test_redline.cfg", "user://test_redline_owner.cfg", RedlineAdmin.path]:
		DirAccess.remove_absolute(f)
	Prefs.load_prefs()
	Prefs.apply_all()
	var opts := _parse_args(OS.get_cmdline_user_args())
	var files := _find_tests(opts["dir"], opts["dir"] != DEFAULT_DIR)
	files.append_array(_stage_text_fixtures(opts["dir"]))
	files.sort()
	for path in files:
		if opts["filter"] != "" and not path.contains(opts["filter"]):
			continue
		await _run_file(path, opts["timeout"])
	await get_tree().process_frame
	_check_stray_errors("after last test")
	print("SUMMARY passed=%d failed=%d" % [_passed, _failed])
	OS.remove_logger(_capture)
	get_tree().quit(1 if (_failed > 0 or _passed == 0) else 0)

func _parse_args(args: PackedStringArray) -> Dictionary:
	var opts := {"filter": "", "dir": DEFAULT_DIR, "timeout": 30.0}
	for a in args:
		if a.begins_with("--filter="):
			opts["filter"] = a.substr(9)
		elif a.begins_with("--dir="):
			opts["dir"] = a.substr(6)
		elif a.begins_with("--timeout="):
			opts["timeout"] = a.substr(10).to_float()
	return opts

func _find_tests(dir_path: String, include_fixtures: bool) -> PackedStringArray:
	var out: PackedStringArray = []
	if not include_fixtures and dir_path.begins_with(FIXTURES_DIR):
		return out
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for sub in dir.get_directories():
		if NON_TEST_DIRS.has(sub):
			continue
		out.append_array(_find_tests(dir_path.path_join(sub), include_fixtures))
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
	return out

## Fixtures that must not be parsed at import time are stored as *.gd.txt;
## copy them to user:// as .gd so the runner can load them.
func _stage_text_fixtures(dir_path: String) -> PackedStringArray:
	var out: PackedStringArray = []
	if not dir_path.begins_with(FIXTURES_DIR):
		return out
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	DirAccess.make_dir_recursive_absolute("user://staged_fixtures")
	for f in dir.get_files():
		if f.ends_with(".gd.txt"):
			var dest := "user://staged_fixtures/" + f.trim_suffix(".txt")
			var text := FileAccess.get_file_as_string(dir_path.path_join(f))
			var fa := FileAccess.open(dest, FileAccess.WRITE)
			fa.store_string(text)
			fa.close()
			out.append(dest)
	return out

func _report(name: String, problems: PackedStringArray) -> void:
	if problems.is_empty():
		_passed += 1
		print("PASS ", name)
	else:
		_failed += 1
		print("FAIL ", name, ": ", "; ".join(problems))

func _run_file(path: String, timeout: float) -> void:
	_check_stray_errors("before " + path)
	var script: GDScript = load(path) as GDScript
	var load_errors := _capture.take()
	if script == null or not script.can_instantiate() or not load_errors.is_empty():
		load_errors.insert(0, "script failed to load cleanly")
		_report(path, load_errors)
		return
	var methods: PackedStringArray = []
	for m in script.get_script_method_list():
		var mname: String = m["name"]
		if mname.begins_with("test_") and not methods.has(mname):
			methods.append(mname)
	if methods.is_empty():
		_report(path, ["no test_* methods found"])
		return
	for mname in methods:
		var obj: Object = script.new()
		if not obj is TestCase:
			_report(path, ["test script does not extend TestCase"])
			if obj is Node:
				(obj as Node).free()
			return
		var t := obj as TestCase
		add_child(t)
		var state := {"done": false}
		_invoke(t, mname, state)
		var start := Time.get_ticks_msec()
		var limit := maxf(timeout, t.timeout_s)  # long tests (bot matches) raise their own limit
		while not state["done"] and (Time.get_ticks_msec() - start) < int(limit * 1000.0):
			await get_tree().process_frame
		var problems: PackedStringArray = t._failures.duplicate()
		if not state["done"]:
			problems.append("timed out after %.1f s" % limit)
		var allowed := t._allowed_errors
		remove_child(t)
		t.queue_free()
		# Let deferred calls and frees run so their errors are charged to this test.
		await get_tree().process_frame
		await get_tree().process_frame
		var errors := _capture.take()
		if errors.size() > allowed:
			problems.append("engine errors: " + " | ".join(errors))
		_report("%s::%s" % [path.trim_prefix("res://"), mname], problems)

## Errors logged outside any test (e.g. late deferred work) still fail the run.
func _check_stray_errors(where: String) -> void:
	var stray := _capture.take()
	if not stray.is_empty():
		_report("(errors outside tests, %s)" % where, stray)

func _invoke(t: TestCase, mname: String, state: Dictionary) -> void:
	await t.before_each()
	await t.call(mname)
	await t.after_each()
	state["done"] = true
