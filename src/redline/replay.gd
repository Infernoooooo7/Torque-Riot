class_name RedlineReplay
extends Node
## Race replays (2.13): while an offline race runs, every car's place and state is written down EVERY ticks;
## from the results it is played back on the same circuit by the same cars, which are shown the way a phone
## shows a friend's car (RedlineCar.apply_remote_state), so smoke, flames, sparks and sound come by themselves.
## Also written down: tricks, wrecks, nitro taps, hit traffic (the mode's own events) and the weather.

const EVERY := 3  ## ticks between two samples
const STRIDE := 14  ## place, velocity, turn (quaternion), flags, steering, tank, hidden
const TAIL_S := 6.0  ## s kept after you cross the line
const LONGEST_S := 900.0
const SHORTEST_S := 2.0  ## less isn't worth watching
const JUMP := 6.0  ## m more than its speed explains between two samples: set back on the road
const SLOW := 0.35
const SETTLE := 14  ## ticks the cars still run after a change while paused, to stand right
const TAKE_OVER := 3  ## ticks at the start in which the physics still writes a car's old place back
const KINDS: Array[String] = ["car_wreck", "car_stunt", "car_nitro", "civ_hit", "civ_back"]
const RAIN := "rain"
const VIEWS: Array[String] = ["tv", "chase", "far", "hood"]
const VIEW_NAMES: Array[String] = ["TV", "Behind", "Far", "Bonnet"]

## What one car did. `first` = the sample it was there from.
class Track:
	var first: int = 0
	var data: PackedFloat32Array = []

var session: MatchSession
var view: RedlineReplayView
var time: float = 0.0
var playing: bool = false
var paused: bool = false
var slow: bool = false
var watched: int = -1
var camera_view: String = VIEWS[0]
var _tracks: Dictionary = {}  ## kart_id -> Track
var _samples: int = 0
var _events: Array = []  ## [s, kind, args]
var _next: int = 0  ## the event due next
var _tick: int = 0
var _finished_at: float = -1.0
var _street_from: float = 0.0  ## the traffic's clock at 0 s
var _wet: Vector2 = Vector2(-1, -1)  ## raining, wetness as last written down
var _settle: int = 0
var _fresh: int = 0
var _at: Dictionary = {}  ## kart_id -> the sample it is shown from

func setup(p_session: MatchSession) -> void:
	name = "Replay"
	process_physics_priority = -1  # before the cars
	session = p_session
	session.event_applied.connect(_on_event)

## s written down so far.
func length() -> float:
	return maxf(0.0, (_samples - 1) * EVERY / float(NetConstants.TICK_RATE))

func can_watch() -> bool:
	return Net.state == Net.State.OFFLINE and session.mode != null and session.mode.over and length() >= SHORTEST_S

## Free Ride changes worlds under way and has no end.
func _wanted() -> bool:
	var mode := session.mode as RaceMode
	return mode != null and mode.go and not mode.over and not mode is RedlineFreeRide and Net.state == Net.State.OFFLINE \
		and length() < LONGEST_S and (_finished_at < 0.0 or length() < _finished_at + TAIL_S)

func _physics_process(_delta: float) -> void:
	if playing:
		_play()
	elif _wanted():
		if _tick % EVERY == 0:
			_sample()
		_tick += 1

# ---------------------------------------------------------------- writing it down

func _sample() -> void:
	var street := (session.mode as RedlineMode).civilians
	if _samples == 0 and street != null:
		_street_from = street.time
	var wet := Vector2(float(session.arena.is_raining()), session.arena.wetness)
	if wet != _wet:
		_wet = wet
		_events.append([_now(), RAIN, [wet.x > 0.0, wet.y]])
	for id: int in session.karts:
		var car := session.karts[id] as RedlineCar
		if car == null:
			continue
		if not _tracks.has(id):
			_tracks[id] = Track.new()
			(_tracks[id] as Track).first = _samples
		var p := car.get_kart_position()
		var v := car.get_velocity()
		var q := car.body_basis().get_rotation_quaternion()
		(_tracks[id] as Track).data.append_array([p.x, p.y, p.z, v.x, v.y, v.z, q.x, q.y, q.z, q.w,
			float(Snapshot.flags_for(car)), car.get_input().steer, car.nitro, float(car.disabled)])
	_samples += 1

func _now() -> float:
	return _tick / float(NetConstants.TICK_RATE)

func _on_event(kind: String, a: Array) -> void:
	if playing or not _wanted():
		return
	if KINDS.has(kind):
		_events.append([_now(), kind, a.duplicate()])
	elif kind == "race_finish" and int(a[0]) == session.local_kart_id:
		_finished_at = _now()

# ---------------------------------------------------------------- watching it

func start() -> void:
	if playing or not can_watch():
		return
	playing = true
	paused = false
	watched = session.local_kart_id
	session.muted = true
	session.set_physics_process(false)  # the race is over: nobody steers, nothing counts
	session.hud.visible = false
	session.hud.process_mode = Node.PROCESS_MODE_DISABLED
	var fx := session.redline_fx
	if fx != null:
		fx.finish.leave()
	for id: int in _tracks:
		if session.karts.has(id):
			var car := session.karts[id] as RedlineCar
			car.set_ghost(false)
			car.set_shown(true)
			(car.visual as RedlineCarVisual).wear.clear()
	_fresh = TAKE_OVER
	seek(0.0)
	_aim()
	view = RedlineReplayView.new()
	view.replay = self
	var layer := CanvasLayer.new()
	layer.name = "ReplayLayer"
	layer.layer = PhotoMode.LAYER
	add_child(layer)
	layer.add_child(view)
	view.closed.connect(stop)

func stop() -> void:
	if not playing:
		return
	set_slow(false)
	seek(length())
	_run_cars(true)
	playing = false
	paused = false
	for id: int in _tracks:
		if session.karts.has(id):
			(session.karts[id] as RedlineCar).set_shown(false)
	watched = session.local_kart_id
	camera_view = VIEWS[0]
	_aim()
	view.get_parent().queue_free()
	view = null
	session.hud.process_mode = Node.PROCESS_MODE_INHERIT
	session.hud.visible = true
	session.set_physics_process(true)
	session.muted = false

func _exit_tree() -> void:
	if playing:
		Engine.time_scale = 1.0

func set_paused(on: bool) -> void:
	if not on and time >= length():
		seek(0.0)
	paused = on
	_run_cars(not on)
	_speed()

func set_slow(on: bool) -> void:
	slow = on
	_speed()

func _speed() -> void:
	if session.redline_fx != null:
		session.redline_fx.slow_motion.stop()
		session.redline_fx.slow_motion.allowed = not slow or not playing
	Engine.time_scale = SLOW if slow and not paused else 1.0

func next_view() -> void:
	camera_view = VIEWS[(VIEWS.find(camera_view) + 1) % VIEWS.size()]
	_aim()

func next_car(step: int = 1) -> void:
	var ids := _tracks.keys().filter(func(id: int) -> bool: return session.karts.has(id))
	watched = ids[posmod(ids.find(watched) + step, ids.size())]
	_aim()

func _aim() -> void:
	var cam := session.redline_fx.camera if session.redline_fx != null else null
	if cam == null or not session.karts.has(watched):
		return
	cam.hold = false
	cam.follow(session.karts[watched])
	if camera_view == VIEWS[0]:
		cam.start_tv(session.redline_fx.finish.tv_points())
	else:
		cam.set_view(camera_view)
	cam.lens().current = true
	_stand()

## Paused: the cars and the smoke stand still, but only after they took up their places.
func _stand() -> void:
	if paused:
		_run_cars(true)
		_settle = SETTLE

func _run_cars(on: bool) -> void:
	_settle = 0
	var to := Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	for id: int in session.karts:
		(session.karts[id] as Node).process_mode = to
	if session.redline_fx != null:
		session.redline_fx.process_mode = to
		if session.redline_fx.camera != null:
			session.redline_fx.camera.hold = not on

func _play() -> void:
	if _fresh > 0:
		_fresh -= 1
		_at.clear()
		_show()
		return
	if paused:
		if _settle > 0:
			_settle -= 1
			if _settle == 0:
				_run_cars(false)
	else:
		time = minf(time + 1.0 / NetConstants.TICK_RATE, length())
		while _next < _events.size() and float(_events[_next][0]) <= time:
			_apply(_events[_next])
			_next += 1
	_show()
	if not paused and time >= length():
		set_paused(true)

func seek(to: float) -> void:
	time = clampf(to, 0.0, length())
	_at.clear()
	var mode := session.mode as RedlineMode
	if mode.civilians != null:
		mode.civilians.hits.clear()
		mode.civilians.time = _street_from + time
	_next = 0
	var rain: Array = []
	while _next < _events.size() and float(_events[_next][0]) <= time:
		var e: Array = _events[_next]
		if e[1] == RAIN:
			rain = e
		elif str(e[1]).begins_with("civ_"):
			_apply(e)
		_next += 1
	if not rain.is_empty():
		_apply(rain)
	_show()
	_stand()

func _apply(e: Array) -> void:
	var a: Array = e[2]
	if e[1] == RAIN:
		if session.arena.is_raining() != bool(a[0]) or session.arena.wetness != float(a[1]):
			session.arena.set_rain(a[0], a[1])
		return
	var street := (session.mode as RedlineMode).civilians
	var car := session.karts.get(int(a[0])) as RedlineCar  # the race's rules hear nothing of it: it is over
	match str(e[1]):
		"civ_hit" when street != null:
			street.knock(int(a[1]), RedlineCivilians.unpack(a.slice(1)))
		"civ_back" when street != null:
			street.back(int(a[0]))
		"car_wreck" when car != null:
			car.wreck(int(a[2]))
		"car_stunt" when car != null:
			car.show_stunt(int(a[1]), int(a[2]), int(a[3]), float(a[4]))
		"car_nitro" when car != null:
			car.agree_level(int(a[1]))

## Every car where it was at `time`.
func _show() -> void:
	var mode := session.mode as RedlineMode
	if mode.civilians != null:
		mode.civilians.time = _street_from + time
	var at := time * NetConstants.TICK_RATE / EVERY
	for id: int in _tracks:
		var car := session.karts.get(id) as RedlineCar
		if car != null:
			_pose(id, car, _tracks[id], at)

func _pose(id: int, car: RedlineCar, t: Track, at: float) -> void:
	var d := t.data
	var n := d.size() / STRIDE
	var i := clampi(floori(at) - t.first, 0, n - 1)
	var a := i * STRIDE
	var b := mini(i + 1, n - 1) * STRIDE
	var k := clampf(at - t.first - i, 0.0, 1.0)
	var pa := Vector3(d[a], d[a + 1], d[a + 2])
	var pb := Vector3(d[b], d[b + 1], d[b + 2])
	var va := Vector3(d[a + 3], d[a + 4], d[a + 5])
	var vb := Vector3(d[b + 3], d[b + 4], d[b + 5])
	var step := EVERY / float(NetConstants.TICK_RATE)
	if _jumps(pa, va, pb, vb):  # stands where it was until it is set down elsewhere
		k = 0.0
		pb = pa
		vb = va
	var pos := pa.cubic_interpolate_in_time(pb, pa - va * step, pb + vb * step, k, 1.0, -1.0, 2.0) if k > 0.0 else pa
	var q := Quaternion(d[a + 6], d[a + 7], d[a + 8], d[a + 9]).normalized()
	if k > 0.0:
		q = q.slerp(Quaternion(d[b + 6], d[b + 7], d[b + 8], d[b + 9]).normalized(), k)
	var hidden := d[a + 13] > 0.0 or at < t.first
	var was := int(_at.get(id, -1))
	if hidden != car.disabled:
		car.set_disabled(hidden)
	if was < 0 or i > 0 and was != i and _jumps(Vector3(d[a - STRIDE], d[a - STRIDE + 1], d[a - STRIDE + 2]),
			Vector3(d[a - STRIDE + 3], d[a - STRIDE + 4], d[a - STRIDE + 5]), pa, va):
		car.set_down(pos, va.lerp(vb, k), q)
	_at[id] = i
	var s := Snapshot.KartState.new()
	s.plates = roundi(lerpf(d[a + 12], d[b + 12], k) * RedlineCar.TANK_STEPS)
	car.apply_snapshot_extra(s)
	car.apply_remote_state(pos, va.lerp(vb, k), q, int(d[a + 10]))
	var f := InputFrame.new()
	f.steer = lerpf(d[a + 11], d[b + 11], k)
	car.set_input(f)

static func _jumps(pa: Vector3, va: Vector3, pb: Vector3, vb: Vector3) -> bool:
	return pa.distance_to(pb) > maxf(va.length(), vb.length()) * EVERY / NetConstants.TICK_RATE + JUMP

func car_name(id: int) -> String:
	return "You" if id == session.local_kart_id else str(session.names.get(id, ""))
