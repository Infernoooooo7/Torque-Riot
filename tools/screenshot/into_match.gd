extends Node
## Pictures of the way from a menu into a match (2.2), every N frames:
##   $GODOT --path . --fixed-fps 60 res://tools/screenshot/into_match.tscn -- --mode=redline --every=12 --shots=20 --out=builds/shots/new/match

func _ready() -> void:
	var opt := {"mode": "scrap_brawl", "every": "12", "shots": "20", "out": "builds/shots/new/match", "size": "1585x720"}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var dims := str(opt["size"]).split("x")
	DisplayServer.window_set_size(Vector2i(int(dims[0]), int(dims[1])))
	get_window().size = Vector2i(int(dims[0]), int(dims[1]))
	Prefs.set_value("profile", "practice_mode", opt["mode"], false)
	Prefs.set_value("profile", "howto_seen", 99, false)
	if opt["mode"] == Redline.MODE:
		Redline.pending = RedlineCareer.quick_race("neon_bay", 1, 7, "easy", "clear", RedlineProfile.player_look(), 5)
	await get_tree().process_frame
	reparent(get_tree().root)  # outlives the change of scene
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	Transition.go("res://src/main/drive_test.tscn")
	for i in int(opt["shots"]):
		for k in int(opt["every"]):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://%s_%d.png" % [opt["out"], i]))
	get_tree().quit()
