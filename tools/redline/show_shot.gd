extends Node
## Renders of REDLINE's show (scripts/screenshot.sh with SCENE=res://tools/redline/show_shot.tscn):
##   --show=nitro   flat out with the tank kept full          --show=drift   long drifts
##   --show=wet     flat out in the rain                      --show=intro   the fly-by
##   --show=finish  crosses the line at --at=<frame>          --show=scrape  along the barrier
## Drives through InputFrames like any driver; only the tank is topped up (and the finish announced).

const STEER_GAIN := 3.0
const AHEAD_S := 0.55

var scene: Node
var session: MatchSession
var kind: String = "nitro"
var at: int = 600
var tick_no: int = 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--show="):
			kind = a.substr(7)
		elif a.begins_with("--at="):
			at = a.substr(5).to_int()
	if kind != "intro":
		Redline.pending = {"redline_intro": false}
	Redline.pending.merge({"race_laps": 2, "weather": "storm" if kind == "wet" else "clear", "player_look": {"car": "falcata_v10"}})
	scene = (load("res://src/main/drive_test.tscn") as PackedScene).instantiate()
	add_child(scene)
	session = scene.get("session")
	session.input_source = _drive

func _drive(_tick: int) -> InputFrame:
	tick_no += 1
	var car := session.karts[session.local_kart_id] as RedlineCar
	var path := (session.arena as RaceTrack).path
	var i := path.closest(car.get_kart_position())
	var lane := (session.arena as RaceTrack).track_def.road_width * 0.5 - 0.6 if kind == "scrape" else 0.0
	var s := path.dist_of(i) + 12.0 + car.get_speed() * AHEAD_S
	var to := path.pos_at(s) + path.right_at(path.index_at(s)) * lane - car.get_kart_position()
	var want := atan2(-to.x, -to.z)
	var err := wrapf(car.heading - want, -PI, PI)
	var f := InputFrame.make(1.0, clampf(err * STEER_GAIN, -1.0, 1.0))
	if kind == "drift":
		f.drift = car.get_speed() > 30.0 and tick_no % 300 > 90
		if f.drift:
			f.steer = clampf(f.steer * 1.5 + (0.55 if (tick_no / 300) % 2 == 0 else -0.55) , -1.0, 1.0)
	if kind in ["nitro", "wet", "finish"] and tick_no > 260:
		car.nitro = maxf(car.nitro, 0.7)
		f.fire = true
	if kind == "finish" and tick_no == at:
		session.emit_event("race_lap", [session.local_kart_id, 1, 71.42])
		session.emit_event("race_finish", [session.local_kart_id, 1, 143.18])
	return f
