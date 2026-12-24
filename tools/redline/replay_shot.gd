extends Node
## Pictures of a race replay: races for --secs, opens the results, watches it again. Not shipped.
##   --track=costa_alta --secs=14 --dir=builds/shots/replay --game=<arcade id>

func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return fallback

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	await _ticks(4)
	await RenderingServer.frame_post_draw
	var dir := _arg("dir", "builds/shots/replay")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
	print("SHOT ", n)
	RenderingServer.render_loop_enabled = false

func _ready() -> void:
	Prefs.set_value("profile", "howto_seen", 99)
	Prefs.set_value("profile", "practice_mode", Redline.MODE)
	GraphicsSettings.set_preset("MEDIUM")
	var look := {"car": "falcata_v10", "paint": "1f6fe0", "livery": "centre", "second": "f2f2ef", "finish": "gloss"}
	Redline.pending = RedlineArcade.race(_arg("game", "wreck_run"), _arg("track", "costa_alta"), 5, "normal", "clear", look, 5)
	var d: Node = load("res://src/main/drive_test.tscn").instantiate()
	add_child(d)
	await _ticks(3)
	var s: MatchSession = d.get("session")
	var brain := RedlineDriver.new(s.arena.get_waypoints())
	brain.setup_race(s, s.local_kart_id, 11)
	s.input_source = func(tick: int) -> InputFrame: return brain.think(s.karts[s.local_kart_id], tick)
	RenderingServer.render_loop_enabled = false
	while not (s.mode as RaceMode).go:
		await get_tree().physics_frame
	await _ticks(int(float(_arg("secs", "14")) * 60.0))
	var order: Array = s.karts.keys()
	for i in order.size():
		s.emit_event("race_finish", [order[i], i + 1, 60.0 + i])
	s.mode.host_end()
	await _ticks(5)
	if s.hud.results == null:
		(s.hud.get("card") as RedlineFinishCard).closed.emit()
	await _ticks(150)
	RenderingServer.render_loop_enabled = true
	await _ticks(3)
	await _shot("0_results")
	(s.hud.results.find_child("Replay", true, false) as Button).pressed.emit()
	var r: RedlineReplay = s.hud.get("replay")
	await _ticks(40)
	r.seek(r.length() * 0.45)
	await _ticks(50)
	await _shot("1_tv")
	r.view._left = 0.0
	await _ticks(70)
	await _shot("2_tv_clean")
	r.next_view()
	await _ticks(30)
	await _shot("3_behind")
	r.next_car()
	r.next_view()
	r.next_view()
	await _ticks(30)
	await _shot("4_bonnet_rival")
	r.set_paused(true)
	r.next_view()
	await _ticks(40)
	await _shot("5_paused_tv")
	r.stop()
	await _ticks(10)
	await _shot("6_back")
	get_tree().quit()
