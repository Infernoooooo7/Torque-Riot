extends Node
## Renders of REDLINE's show in one run (the first frames of a software renderer take minutes, so every
## picture comes from the same process): the fly-by, nitro, a drift, the barrier, a wet road, the finish,
## its card. Usage: scripts/screenshot.sh with SCENE=res://tools/redline/show_shot.tscn and
##   --shots=intro,nitro,drift,scrape,wet,finish,card (any part, in this order)  --dir=screenshots/redline
## plus drive_test.gd's own arguments. It drives through InputFrames like any driver; only the tank is
## topped up, the weather switched and the finish announced.

const STEER_GAIN := 3.0
const AHEAD_S := 0.55
const RUN_UP_SCALE := 0.1  ## 3D scale between pictures
const FULL_FRAMES := 14  ## drawn at full size before a picture
## name -> ticks this part lasts; its picture is its last frame
const PARTS := {"intro": 110, "nitro": 430, "drift": 330, "scrape": 200, "wet": 330, "finish": 70, "card": 170}

var session: MatchSession
var shots: PackedStringArray = PackedStringArray(PARTS.keys())
var dir: String = "screenshots/redline"
var part: int = -1
var left: int = 0
var tick_no: int = 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8).split(",")
		elif a.begins_with("--dir="):
			dir = a.substr(6)
	Prefs.set_value("profile", "howto_seen", 99, false)
	Redline.pending = {"redline_intro": shots.has("intro"), "race_laps": 2, "weather": "clear", "player_look": {"car": "falcata_v10"}}
	var scene := (load("res://src/main/drive_test.tscn") as PackedScene).instantiate()
	add_child(scene)
	session = scene.get("session")
	session.input_source = _drive
	if not shots.has("intro"):
		(session.mode as RaceMode).countdown_left = 0.5
	_next()

func _next() -> void:
	part += 1
	if part >= shots.size():
		get_tree().quit()
		return
	left = PARTS[shots[part]]
	if shots[part] == "nitro" and session.redline_fx.intro.running:
		session.redline_fx.intro.skip()
		(session.mode as RaceMode).countdown_left = 0.5
	if shots[part] == "wet":
		session.shifts.set_weather("storm")
	if shots[part] == "finish":
		session.emit_event("race_lap", [session.local_kart_id, 1, 71.42])
		session.emit_event("race_finish", [session.local_kart_id, 1, 143.18])

func _process(_delta: float) -> void:
	get_viewport().scaling_3d_scale = GraphicsSettings.current.render_scale if left < FULL_FRAMES else RUN_UP_SCALE

func _physics_process(_delta: float) -> void:
	left -= 1
	if left != 0:
		return
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://%s/show_%s.png" % [dir, shots[part]])
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	get_viewport().get_texture().get_image().save_png(path)
	print("SCREENSHOT %s  draws %d  tris %dk" % [shots[part], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)])
	_next()

func _drive(_tick: int) -> InputFrame:
	tick_no += 1
	var now := shots[mini(part, shots.size() - 1)]
	var car := session.karts[session.local_kart_id] as RedlineCar
	var track := session.arena as RaceTrack
	var i := track.path.closest(car.get_kart_position())
	var lane := track.track_def.road_width * 0.5 + 0.4 if now == "scrape" else 0.0
	var s := track.path.dist_of(i) + 12.0 + car.get_speed() * AHEAD_S
	var to := track.path.pos_at(s) + track.path.right_at(track.path.index_at(s)) * lane - car.get_kart_position()
	var err := wrapf(car.heading - atan2(-to.x, -to.z), -PI, PI)
	var f := InputFrame.make(1.0, clampf(err * STEER_GAIN, -1.0, 1.0))
	if now == "drift":
		f.throttle = 1.0 if car.get_speed() < 48.0 else -0.2
		f.drift = left < 200 and car.get_speed() > 25.0
		if f.drift and not car.is_drifting():
			f.steer = 1.0 if err > 0.0 else -1.0
	if now == "wet" and car.get_speed() > 58.0:
		f.throttle = 0.2  # slow enough to hold the road, or there is only gravel to see
	if now == "nitro":
		car.nitro = maxf(car.nitro, 0.7)
		f.fire = true
	return f
