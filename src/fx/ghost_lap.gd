class_name GhostLap
extends Node3D
## Time Trial ghost (0.13.0): records the local car's lap (position + heading, SAMPLE_HZ) and, when a lap
## beats the saved ghost for this circuit, keeps it in user://ghosts/<track>.json. While you drive, the
## best lap replays as a see-through car (no physics, presentation only, this device only).

const SAMPLE_HZ := 20.0
const DIR := "user://ghosts"

var session: MatchSession
var car: KartVisual
var _track_id: String = ""
var _ghost: Dictionary = {}  ## {"time": float, "samples": [[t, x, z, heading], ...]}
var _rec: Array = []
var _next_sample: float = 0.0

static func path_for(track_id: String) -> String:
	return DIR.path_join(track_id + ".json")

static func save_ghost(track_id: String, lap_time: float, samples: Array) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open(path_for(track_id), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"time": lap_time, "samples": samples}))

static func load_ghost(track_id: String) -> Dictionary:
	if not FileAccess.file_exists(path_for(track_id)):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path_for(track_id)))
	return data if data is Dictionary and (data as Dictionary).has("samples") else {}

## [position, heading] at lap time `t` (linear between samples; holds the ends).
static func sample_at(samples: Array, t: float) -> Array:
	if samples.is_empty():
		return [Vector3.ZERO, 0.0]
	var i := 0
	while i < samples.size() - 2 and float(samples[i + 1][0]) < t:
		i += 1
	var a: Array = samples[i]
	var b: Array = samples[mini(i + 1, samples.size() - 1)]
	var span := maxf(0.0001, float(b[0]) - float(a[0]))
	var k := clampf((t - float(a[0])) / span, 0.0, 1.0)
	return [Vector3(lerpf(float(a[1]), float(b[1]), k), 0.0, lerpf(float(a[2]), float(b[2]), k)),
		lerp_angle(float(a[3]), float(b[3]), k)]

func setup(p_session: MatchSession) -> void:
	session = p_session
	name = "GhostLap"
	var race := session.mode as RaceMode
	_track_id = str(race.track().track_def.id) if race != null and race.track() != null else ""
	_ghost = load_ghost(_track_id)
	car = KartVisual.new()
	car.name = "GhostCar"
	add_child(car)
	car.look = Prefs.look()
	car.setup_preview()
	car.apply_look(Prefs.look(), 0)
	car.set_ghost_look(true)
	car.visible = false
	session.event_applied.connect(_on_event)

func _lap_time() -> float:
	var race := session.mode as RaceMode
	var st := race.state(session.local_kart_id) if race != null else {}
	if st.is_empty() or not race.go or not bool(st["started"]) or bool(st["finished"]):
		return -1.0
	return race.race_time - float(st["lap_start"])

func _physics_process(delta: float) -> void:
	if session == null or not session.karts.has(session.local_kart_id):
		return
	var t := _lap_time()
	if t < 0.0:
		car.visible = false
		return
	_next_sample -= delta
	if _next_sample <= 0.0:
		_next_sample = 1.0 / SAMPLE_HZ
		var k := session.karts[session.local_kart_id] as Kart
		var p := k.get_kart_position()
		_rec.append([snappedf(t, 0.001), snappedf(p.x, 0.01), snappedf(p.z, 0.01), snappedf(k.heading, 0.001)])
	var samples: Array = _ghost.get("samples", [])
	car.visible = not samples.is_empty() and t <= float(_ghost.get("time", 0.0))
	if car.visible:
		var pose := sample_at(samples, t)
		car.global_transform = Transform3D(Basis(Vector3.UP, float(pose[1])), pose[0])

## My lap is done: a new best becomes the ghost; recording starts over for the next lap.
func _on_event(kind: String, a: Array) -> void:
	if kind != "race_lap" or int(a[0]) != session.local_kart_id:
		return
	var lap_time := float(a[2])
	if not _rec.is_empty() and (_ghost.is_empty() or lap_time < float(_ghost.get("time", INF))):
		save_ghost(_track_id, lap_time, _rec)
		_ghost = {"time": lap_time, "samples": _rec}
	_rec = []
	_next_sample = 0.0
