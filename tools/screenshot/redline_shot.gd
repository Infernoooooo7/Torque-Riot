extends Node3D
## Renders of a REDLINE circuit from the chase camera's height (no cars, no HUD), all in one process:
##   --track=neon_bay --at=60,400,1200 [--out=screenshots/tmp/x] [--size=960x540] [--preset=MEDIUM]
##   [--weather=storm] [--car=<file.glb> or --model=<car id>: stands on the racing line] [--view=x,y,z,tx,ty,tz] [--every=N m] ; prints build time and draw counts.

const BACK := 6.2
const UP := 2.1
const FOV := 72.0
const SETTLE := 5

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.substr(k.length() + 3)
	return d

func _ready() -> void:
	var size := _arg("size", "960x540").split("x")
	get_window().size = Vector2i(int(size[0]), int(size[1]))
	GraphicsSettings.preset_name = _arg("preset", "MEDIUM")
	GraphicsSettings.overrides["render_scale"] = 1.0
	GraphicsSettings.overrides["adaptive_resolution"] = false
	GraphicsSettings.apply()
	var track := RedlineTrack.new()
	track.track_def = Redline.track(_arg("track", "neon_bay"))
	add_child(track)
	print("BUILD %.0f ms %s" % [track.build_ms, track.world.timings if track.world != null else {}])
	if _arg("weather", "clear") == "storm":
		track.set_rain(true, 1.0)
	var cam := Camera3D.new()
	cam.fov = FOV
	cam.far = 4000.0
	cam.near = 0.1
	add_child(cam)
	cam.current = true
	var car: Node3D = null
	if _arg("model", "") != "":  # a REDLINE car as the game shows it (id from data/redline/cars)
		var v := RedlineCarVisual.new()
		car = v
		track.add_child(v)
		v.setup_preview()
		v.apply_look({"car": _arg("model", "")}, 0)
	if _arg("car", "") != "":
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(_arg("car", ""), state) == OK:
			car = doc.generate_scene(state) as Node3D
			for n in car.find_children("*_LOD*", "", true, false):
				(n as Node3D).visible = false
			track.add_child(car)
	var shots: Array = []
	for a in _arg("at", "").split(",", false):
		shots.append(float(a))
	if _arg("every", "") != "":
		var s := 0.0
		while s < track.path.length:
			shots.append(s)
			s += float(_arg("every", ""))
	var out := _arg("out", "screenshots/tmp/redline")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out).get_base_dir())
	var views: Array = []
	for s: float in shots:
		var i := track.path.index_at(s)
		var p := track.path.surface_point(s, track.line_offset(i) * 0.6)
		var d := track.path.dir_at(s)
		if OS.get_cmdline_user_args().has("--top"):
			views.append([p + Vector3.UP * float(_arg("height", "60")) - d * 20.0, p + d * 5.0, "top%d" % int(s)])
			continue
		views.append([p + Vector3.UP * UP - d * BACK, track.path.pos_at(s + 14.0) + Vector3.UP * 1.4, "%d" % int(s)])
	if _arg("view", "") != "":
		var v := _arg("view", "").split(",")
		views.append([Vector3(float(v[0]), float(v[1]), float(v[2])), Vector3(float(v[3]), float(v[4]), float(v[5])), "view"])
	cam.look_at_from_position(views[0][0], views[0][1])
	for _k in 8 + track._road_probes.size() * 7:  # reflection probes render a face per frame
		await get_tree().process_frame
	for v: Array in views:
		if car != null and str(v[2]).is_valid_int():
			var s := float(v[2])
			var i := track.path.index_at(s)
			car.global_transform = Transform3D(Basis.looking_at(track.path.dirs[i], track.path.up_at(i)), track.path.surface_point(s, track.line_offset(i) * 0.6))
		cam.look_at_from_position(v[0], v[1])
		for _k in SETTLE:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var file := ProjectSettings.globalize_path("res://%s_%s.png" % [out, v[2]])
		get_viewport().get_texture().get_image().save_png(file)
		print("SHOT %s draws=%d tris=%d" % [v[2], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()
