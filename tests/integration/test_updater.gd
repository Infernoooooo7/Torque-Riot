extends TestCase
## 0.12.3 (owner): in-app updater. On launch (Android) and from Settings > Updates the game asks
## GitHub Releases for the latest build, shows what's new, downloads the APK into its own storage and
## opens Android's install prompt. Here the "GitHub" side is a local HTTP server (python3).

const STALL_PORT := 47811
const PORT := 47861

func _release(tag: String, assets: Array = [{"name": "torque_riot.apk", "size": 1234,
		"browser_download_url": "https://example.invalid/torque_riot.apk"}]) -> Dictionary:
	return {"tag_name": tag, "body": "New: things", "html_url": "https://example.invalid/r", "assets": assets}

func test_version_compare() -> void:
	assert_true(Updater.is_newer("v0.12.3", "0.12.2"))
	assert_true(Updater.is_newer("0.13.0", "0.12.9"))
	assert_true(Updater.is_newer("1.0", "0.99.99"))
	assert_false(Updater.is_newer("v0.12.2", "0.12.2"), "same version")
	assert_false(Updater.is_newer("v0.12.1", "0.12.2"), "older")
	assert_true(Updater.is_newer("v0.12.10", "0.12.9"), "numeric, not text, compare")

func test_parse_release() -> void:
	var info := Updater.parse_release(_release("v9.0.0"), "torque_riot.apk", "0.12.2")
	assert_eq(info["version"], "9.0.0")
	assert_eq(info["notes"], "New: things")
	assert_eq(int(info["size"]), 1234)
	assert_true(str(info["url"]).ends_with("torque_riot.apk"))
	assert_true(Updater.parse_release(_release("v0.12.2"), "torque_riot.apk", "0.12.2").is_empty(), "not newer")
	assert_true(Updater.parse_release(_release("v9.0.0", []), "torque_riot.apk", "0.12.2").is_empty(), "no APK attached")
	assert_true(Updater.parse_release("garbage", "torque_riot.apk", "0.12.2").is_empty())
	assert_true(Updater.parse_release({}, "torque_riot.apk", "0.12.2").is_empty())

func test_launch_check_only_on_android_once_and_when_wanted() -> void:
	Updater.launch_checked = false
	assert_false(Updater.should_check_on_launch(false, true), "not on desktop/test runs")
	assert_false(Updater.should_check_on_launch(true, false), "player turned it off")
	assert_true(Updater.should_check_on_launch(true, true))
	Updater.launch_checked = true
	assert_false(Updater.should_check_on_launch(true, true), "once per run")
	Updater.launch_checked = false

func test_apk_may_ask_to_install_packages() -> void:
	var cfg := ConfigFile.new()
	cfg.load("res://export_presets.cfg")
	var perms: Variant = cfg.get_value("preset.0.options", "permissions/custom_permissions", PackedStringArray())
	assert_true(Array(perms).has("android.permission.REQUEST_INSTALL_PACKAGES"), "install permission for updates")

func test_check_and_download_from_a_release_server() -> void:
	var dir := ProjectSettings.globalize_path("user://test_release_server")
	DirAccess.make_dir_recursive_absolute(dir)
	var apk := PackedByteArray()
	for i in 200000:
		apk.append(i % 251)
	var f := FileAccess.open(dir.path_join("torque_riot.apk"), FileAccess.WRITE)
	f.store_buffer(apk)
	f.close()
	var rel := _release("v99.0.0", [{"name": "torque_riot.apk", "size": apk.size(),
		"browser_download_url": "http://127.0.0.1:%d/torque_riot.apk" % PORT}])
	var j := FileAccess.open(dir.path_join("latest.json"), FileAccess.WRITE)
	j.store_string(JSON.stringify(rel))
	j.close()
	var pid := OS.create_process("python3", ["-m", "http.server", str(PORT), "--bind", "127.0.0.1", "--directory", dir])
	assert_gt(pid, 0, "local release server")
	await get_tree().create_timer(1.5).timeout  # python needs a moment to listen
	var up := Updater.new()
	up.api_url = "http://127.0.0.1:%d/latest.json" % PORT
	add_child(up)
	var got := [{}]
	up.checked.connect(func(info: Dictionary) -> void: got[0] = info)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000:  # a loaded machine: python may need a while to listen
		got[0] = {}
		up.check()
		while got[0].is_empty() and Time.get_ticks_msec() - t0 < 15000:
			await get_tree().process_frame
		if not got[0].has("error"):
			break
		await get_tree().create_timer(0.5).timeout
	assert_eq(str(got[0].get("version", "")), "99.0.0", "found the newer build (%s)" % str(got[0]))
	var path := [""]
	var fractions: Array = []
	up.progress.connect(func(fr: float, _b: int, _t: int) -> void: fractions.append(fr))
	up.downloaded.connect(func(p: String) -> void: path[0] = p)
	up.download(got[0])
	t0 = Time.get_ticks_msec()
	while path[0] == "" and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	OS.kill(pid)
	assert_ne(path[0], "", "downloaded")
	assert_eq(FileAccess.get_file_as_bytes(path[0]), apk, "the APK bytes, intact")
	assert_true(path[0].begins_with("user://"), "into the game's own storage (the installer can read it)")
	up.queue_free()

func test_update_dialog_shows_version_notes_and_buttons() -> void:
	var d: Screen = load("res://src/ui/update_dialog.tscn").instantiate()
	d.set("info", {"version": "9.9.9", "notes": "Race guns!", "url": "x", "size": 90_000_000})
	add_child(d)
	await get_tree().process_frame
	var text := ""
	for l: Label in d.find_children("*", "Label", true, false):
		text += l.text + "\n"
	assert_true(text.contains("9.9.9"), "new version shown")
	assert_true(text.contains(Updater.local_version()), "current version shown")
	assert_true(text.contains("Race guns!"), "what's new")
	assert_true(text.contains("MB"), "download size")
	assert_true(d.find_child("UpdateNow", true, false) is Button)
	assert_true(d.find_child("Later", true, false) is Button)
	d.queue_free()

func test_settings_has_an_updates_tab() -> void:
	var s: Screen = load("res://src/ui/settings.tscn").instantiate()
	add_child(s)
	await get_tree().process_frame
	s.call("show_tab", "Updates", false)
	await get_tree().process_frame
	assert_true(s.find_child("CheckUpdates", true, false) is Button, "Check for updates button")
	assert_true(s.find_child("CheckOnLaunch", true, false) != null, "launch check toggle")
	var text := ""
	for l: Label in s.find_children("*", "Label", true, false):
		text += l.text
	assert_true(text.contains(Updater.local_version()), "shows this build's version")
	s.queue_free()

## 2.1 (owner, on the phone: "Stuck at 0?"): before the first byte the box says it is connecting and moves,
## a download that stops moving ends with a clear message, and a second try reports once, not twice.
func test_a_slow_or_dead_download_says_so() -> void:
	var server := TCPServer.new()  # takes the call and never answers
	assert_eq(server.listen(STALL_PORT, "127.0.0.1"), OK)
	var d: Screen = load("res://src/ui/update_dialog.tscn").instantiate()
	d.set("info", {"version": "9.9.9", "notes": "", "url": "http://127.0.0.1:%d/a.apk" % STALL_PORT, "size": 90_000_000})
	add_child(d)
	await get_tree().process_frame
	var go := d.find_child("UpdateNow", true, false) as Button
	var status := d.find_child("Status", true, false) as Label
	var bar := d.find_child("Progress", true, false) as ProgressBar
	for attempt in 2:
		go.pressed.emit()
		var up: Updater = d.get("updater")
		up.stall_s = 1.0
		await get_tree().process_frame
		await get_tree().process_frame
		assert_true(status.text.contains("Connecting"), "says what it waits for (%s)" % status.text)
		assert_true(bar.visible and bar.indeterminate, "and the bar moves")
		assert_true(go.disabled)
		assert_eq(up.progress.get_connections().size(), 1, "one report a try")
		var t0 := Time.get_ticks_msec()
		while go.disabled and Time.get_ticks_msec() - t0 < 8000:
			await get_tree().process_frame
		assert_false(go.disabled, "ready for another try")
		assert_true(status.text.contains("stopped") and status.text.to_lower().contains("try again"), status.text)
	server.stop()
	d.queue_free()

func test_a_cut_off_download_is_not_installed() -> void:
	assert_true(Updater.is_whole(1000, 1000))
	assert_true(Updater.is_whole(1000, 0), "a release that doesn't tell its size")
	assert_false(Updater.is_whole(999, 1000), "cut off")

func test_notes_read_as_plain_text() -> void:
	var t := Updater.plain_notes("# Torque Riot 9: big\n\n- **New map.** Two\n  lines and `code`.\n- Second *one*\n\nSee you.")
	assert_eq(t, "Torque Riot 9: big\n\n•  New map. Two lines and code.\n•  Second one\n\nSee you.")
