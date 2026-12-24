extends Node3D
## A blast in a RIOT arena, a few moments of it. Args after --: --map=desert --out=dir

const AT: Array[float] = [0.05, 0.16, 0.34, 0.7, 1.2]  ## s

func _ready() -> void:
	var map := "desert"
	var out := "builds/shots/blast"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			map = a.substr(6)
		elif a.begins_with("--out="):
			out = a.substr(6)
	DisplayServer.window_set_size(Vector2i(1100, 500))
	GraphicsSettings.set_preset("MEDIUM")
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"bots": 0, "mode": "scrap_brawl", "seed": 5, "map": map, "drums": true}, {})
	var juice := Juice.new()
	add_child(juice)
	juice.setup(s, null)
	var g := s.combat.drums.drums[1]
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 4000.0
	add_child(cam)
	cam.position = g.pos + Vector3(7.5, 2.6, 8.0)
	cam.look_at(g.pos + Vector3.UP * 2.0)
	cam.make_current()
	for _f in 8:
		await get_tree().process_frame
	cam.make_current()
	s.combat.drums._blow(1, -1, s.tick)
	var t := 0.0
	var k := 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out))
	while k < AT.size():
		await get_tree().process_frame
		t += get_process_delta_time()
		if t >= AT[k]:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://%s/%s_%d.png" % [out, map, k]))
			k += 1
	OS.kill(OS.get_process_id())
