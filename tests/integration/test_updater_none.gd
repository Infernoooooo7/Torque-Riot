extends TestCase
## 1.0.2 (owner: "Auto update is broken, gives 404"): the repo has no GitHub Release yet, so
## releases/latest answers 404. That isn't a failure: the game says no update has been published yet
## (and which build you have) instead of showing a server error.

const PORT := 18767

func test_no_release_yet_is_not_an_error() -> void:
	var dir := ProjectSettings.globalize_path("user://test_release_none")
	DirAccess.make_dir_recursive_absolute(dir)  # an empty server: every path is 404
	var pid := OS.create_process("python3", ["-m", "http.server", str(PORT), "--bind", "127.0.0.1", "--directory", dir])
	assert_gt(pid, 0, "local server")
	var up := Updater.new()
	up.api_url = "http://127.0.0.1:%d/latest.json" % PORT
	add_child(up)
	var got := [{}]
	up.checked.connect(func(info: Dictionary) -> void: got[0] = info)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000:  # python may need a moment to listen
		got[0] = {}
		up.check()
		while got[0].is_empty() and Time.get_ticks_msec() - t0 < 15000:
			await get_tree().process_frame
		if not str(got[0].get("error", "")).contains("reach"):
			break
		await get_tree().create_timer(0.5).timeout
	OS.kill(pid)
	assert_false(got[0].has("error"), "404 is not an error (%s)" % str(got[0]))
	assert_true(bool(got[0].get("none_published", false)), "no update published yet")
	assert_true(Updater.status_text(got[0]).contains(Updater.local_version()), "says which build you have: " + Updater.status_text(got[0]))
	assert_false(Updater.status_text(got[0]).contains("404"))
	up.queue_free()

func test_status_texts() -> void:
	assert_eq(Updater.status_text({}), "You're up to date.")
	assert_eq(Updater.status_text({"error": "x"}), "x")
	assert_true(Updater.status_text({"version": "9.9.9"}).contains("9.9.9"))
