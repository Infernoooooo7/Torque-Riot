extends Node
## Photographs every menu page in one run (2.0.1), at the owner's phone shape:
##   xvfb-run -s "-screen 0 1585x720x24" $GODOT --path . --resolution 1585x720 res://tools/screenshot/pages.tscn [-- --only=lobby,garage]
## PNGs go to builds/shots/pages/.

const OUT := "res://builds/shots/pages/"
const SETTLE := 14
const PORT := 47911

func _ready() -> void:
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7).split(",")
	DisplayServer.window_set_position(Vector2i.ZERO)
	Prefs.set_value("access", "reduced_motion", true, false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var ui := "res://src/ui/"
	var pages: Array = [["launch", ui + "launch.tscn"], ["riot_battle", ui + "main_menu.tscn", _tile.bind("battle")], ["riot_race", ui + "main_menu.tscn", _tile.bind("race")],
		["riot_trial", ui + "main_menu.tscn", _tile.bind("trial")], ["riot_daily", ui + "main_menu.tscn", _tile.bind("daily")], ["riot_wifi", ui + "main_menu.tscn", _tile.bind("wifi")],
		["simple_battle", ui + "riot_simple.tscn", func(s: Screen) -> void: s.call("show_mode", "battle")],
		["simple_wifi", ui + "riot_simple.tscn", func(s: Screen) -> void: s.call("show_mode", "wifi")],
		["crash_card", ui + "crash_card.tscn", Callable(), func(_s: Screen) -> void:
			BlackBox.last_stop = "2.17.0 in main_menu, first pictures"
			BlackBox.deaths = ["crash in the phone's native code, 2026-12-25 11:50:00 UTC, crash, SIGSEGV SEGV_MAPERR, on GLThread 88: libexample.so+0x1 first < libexample.so+0x2 second"]],
		["garage", ui + "garage.tscn"], ["wifi", ui + "host_join.tscn"], ["profile", ui + "profile.tscn"], ["stats", ui + "stats_screen.tscn"], ["credits", ui + "credits.tscn"],
		["pause", ui + "pause_menu.tscn"], ["howto", ui + "how_to_play.tscn"], ["results", ui + "results_screen.tscn", Callable(), _results], ["lobby", ui + "lobby.tscn"]]
	for t: String in ["Graphics", "Audio", "Controls", "Accessibility", "Updates", "About"]:
		pages.append(["set_" + t.to_lower(), ui + "settings.tscn", func(s: Screen) -> void: s.call("show_tab", t)])
	pages.append(["set_speedtest", ui + "settings.tscn", func(s: Screen) -> void:
		await get_tree().process_frame
		await get_tree().process_frame
		(s.body.get_parent() as ScrollContainer).ensure_control_visible(s.find_child("EffectCost_redline", true, false) as Control)])
	for t: String in ["home", "quick", "daily", "arcade", "paint"]:
		pages.append(["rl_" + t, "res://src/redline/ui/hub.tscn", func(s: Node) -> void: s.call("show_tab", t)])
	for p: Array in pages:
		if not only.is_empty() and not only.has(p[0]):
			continue
		if p[0] == "lobby":
			Net.host(PORT)
			for i in 4:
				Net.players[i + 2] = {"name": ["Nova", "Dex", "Mika", "Rook"][i], "ready": i % 2 == 0, "look": {"paint": i + 1}, "team": i % 2}
			Net.settings["bots"] = 3
		var s := (load(p[1]) as PackedScene).instantiate() as Screen
		if p.size() > 3:
			(p[3] as Callable).call(s)
		add_child(s)
		if p.size() > 2 and (p[2] as Callable).is_valid():
			(p[2] as Callable).call(s)
		for i in SETTLE:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + str(p[0]) + ".png"))
		print("PAGE ", p[0])
		get_tree().paused = false
		s.queue_free()
		await get_tree().process_frame
	get_tree().quit()

func _tile(s: Screen, id: String) -> void:
	s.call("choose", id)

func _results(s: Screen) -> void:
	s.set("standings", [[0, "Driver", 12], [1, "Nova", 9], [2, "Dex", 7]])
	s.set("awards", {"Most Smashes": "Driver", "Longest Drift": "Nova", "Sharpshooter": "Dex"})
	s.set("race_rows", [["1", "Driver", "2:41.3", "0:52.1", "12"], ["2", "Nova", "+1.8", "0:52.9", "9"], ["3", "Dex", "+4.0", "0:53.3", "7"], ["4", "Mika", "+6.6", "0:53.8", "5"]])
	s.set("cup_title", "Riot Cup — race 2 of 4")
	s.set("cup_rows", [["Driver", 21], ["Nova", 18], ["Dex", 15], ["Mika", 11]])
	s.set("can_rematch", true)
