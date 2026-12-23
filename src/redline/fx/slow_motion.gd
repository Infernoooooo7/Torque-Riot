class_name RedlineSlowMotion
extends Node
## The moments worth seeing: your own stunts and the rivals you wreck run a little slower for a moment.
## Alone only (`allowed`): on a LAN every phone shares the host's clock, there only the camera reacts.

const RISE := 7.0  ## time scale per real second going in
const FALL := 2.6  ## ...and coming back

var session: MatchSession
var fx: RedlineFx
var allowed: bool = true
var running: bool = false
var _to: float = 1.0
var _wait: float = 0.0
var _left: float = 0.0

func setup(p_session: MatchSession, p_fx: RedlineFx) -> void:
	name = "SlowMotion"
	session = p_session
	fx = p_fx
	allowed = Net.state == Net.State.OFFLINE
	session.event_applied.connect(_on_event)

## Your car, once it is there.
func watch(car: RedlineCar) -> void:
	car.stunt_started.connect(func(kind: int, _dir: int, _turns: int, secs: float) -> void: stunt(kind, secs))

func stunt(kind: int, secs: float) -> void:
	var t := fx.TUNING
	if kind == RedlineCar.STUNT_WHIRL:
		_begin(t.whirl_slow, 0.0, t.whirl_slow_s)
	else:  # the middle of the flight
		_begin(t.stunt_slow, secs * t.stunt_slow_from, t.stunt_slow_s)

func _on_event(kind: String, a: Array) -> void:
	if kind == "car_wreck" and int(a[1]) == session.local_kart_id:
		_begin(fx.TUNING.wreck_slow, 0.0, fx.TUNING.wreck_slow_s)
		if fx.camera is RedlineCamera and session.karts.has(int(a[0])):
			(fx.camera as RedlineCamera).glance(session.karts[int(a[0])])

func _begin(to: float, wait: float, secs: float) -> void:
	if not allowed or not fx.budget.slowmo or (fx.finish != null and fx.finish.slow):
		return
	running = true
	_to = to
	_wait = wait
	_left = secs

func stop() -> void:
	if running:
		running = false
		Engine.time_scale = 1.0

func _process(delta: float) -> void:
	advance(delta / maxf(Engine.time_scale, 0.01))

## `real` seconds on.
func advance(real: float) -> void:
	if not running:
		return
	if fx.finish != null and fx.finish.slow:  # the finish has its own
		running = false
		return
	if _wait > 0.0:
		_wait -= real
	elif _left > 0.0:
		_left -= real
		Engine.time_scale = move_toward(Engine.time_scale, _to, RISE * real)
	else:
		Engine.time_scale = move_toward(Engine.time_scale, 1.0, FALL * real)
		running = Engine.time_scale < 1.0

func _exit_tree() -> void:
	stop()
