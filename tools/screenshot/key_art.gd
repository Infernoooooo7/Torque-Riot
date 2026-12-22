extends Node
## Pictures of the running game for the menus (assets/ui/art/): a match with bots driving everything, no
## HUD, frozen at chosen moments and photographed from chosen angles round the player's car. Not shipped.
## Usage (Xvfb + software Vulkan): --scene is not needed, run this scene with drive_test.gd's arguments and
##   --moments=240,420 (ticks after the start)  --name=battle  --dir=builds/shots/art
##   --angles=yaw/distance/height/fov/aim,...  yaw 0 = straight ahead of the car, 180 = behind it;
##   aim = metres the lens looks past the car along its heading (off-centre pictures)

const LAST_TICKS_DRAWN := 12
const RUN_UP_SCALE := 0.1
const FULL_FRAMES := 4
const SIZE := Vector2i(1600, 900)

var session: MatchSession
var cam: Camera3D

func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return fallback

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.size = SIZE
	Prefs.set_value("profile", "howto_seen", 99, false)
	get_viewport().scaling_3d_scale = RUN_UP_SCALE
	if not _arg("look", "").is_empty():
		var parts := _arg("look", "").split(":")
		Redline.pending = {"redline_intro": false, "race_laps": 2, "player_look": {"car": parts[0], "paint": parts[1] if parts.size() > 1 else ""}}
		if parts.size() < 2:
			(Redline.pending["player_look"] as Dictionary).erase("paint")
	var scene := (load("res://src/main/drive_test.tscn") as PackedScene).instantiate()
	scene.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(scene)
	session = scene.get("session")
	if session.mode is RaceMode:
		(session.mode as RaceMode).countdown_left = 0.5
	cam = Camera3D.new()
	cam.process_mode = Node.PROCESS_MODE_ALWAYS
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	var done := 0
	var moments := _arg("moments", "300").split(",")
	for i in moments.size():
		while done < moments[i].to_int():
			# Draw only the last ticks (effects need a few): the rest just runs, many times faster.
			RenderingServer.render_loop_enabled = moments[i].to_int() - done <= LAST_TICKS_DRAWN
			await get_tree().physics_frame
			done += 1
			get_viewport().scaling_3d_scale = RUN_UP_SCALE
		get_tree().paused = true
		await _shoot(i)
		get_tree().paused = false
	get_tree().quit()

func _shoot(moment: int) -> void:
	if session.hud != null:
		session.hud.visible = false
	for n in session.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	for n in session.find_children("*", "Label3D", true, false):
		(n as Label3D).visible = false
	var kart := session.karts[session.local_kart_id] as Kart
	var here := kart.get_kart_position()
	var ahead := kart.forward_dir()
	ahead = Vector3(ahead.x, 0, ahead.z).normalized()
	var k := 0
	for a in _arg("angles", "35/6/1.6/50/0").split(","):
		var p := a.split("/")
		var dir := ahead.rotated(Vector3.UP, deg_to_rad(p[0].to_float()))
		var at := here + Vector3.UP * 0.7 + ahead * p[4].to_float()
		cam.fov = p[3].to_float()
		cam.look_at_from_position(here + dir * p[1].to_float() + Vector3.UP * p[2].to_float(), at)
		cam.current = true
		get_viewport().scaling_3d_scale = 1.0
		for f in FULL_FRAMES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("res://%s/%s_%d%s.png" % [_arg("dir", "builds/shots/art"), _arg("name", "art"), moment, char(97 + k)])
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		get_viewport().get_texture().get_image().save_png(path)
		print("ART ", path)
		k += 1
