class_name RedlineDriftAttack
extends RedlineArcadeMode
## Drift Attack: so many seconds, points for every metre sideways. Slides that follow each other quickly
## are one run and multiply; a run is banked when it ends, and lost against a wall.
## Event: "arcade_run" [id, points, times] for players, whenever the picture should change.

const TELL_S := 0.2

var _runs: Dictionary = {}  ## kart_id -> [points, times], on every peer
var _slides: Dictionary = {}  ## host: kart_id -> Slide

class Slide:
	var secs: float = 0.0
	var pause: float = 0.0
	var untold: float = 0.0

func add_kart(kart_id: int) -> void:
	super.add_kart(kart_id)
	_runs[kart_id] = [0.0, 1]
	_slides[kart_id] = Slide.new()
	if session.is_host:
		(session.karts[kart_id] as RedlineCar).wall_hit.connect(func(speed: float) -> void:
			if speed >= rules.loses_at and float(run_of(kart_id)[0]) > 0.0:
				_drop(kart_id))

func remove_kart(kart_id: int) -> void:
	_runs.erase(kart_id)
	_slides.erase(kart_id)
	super.remove_kart(kart_id)

## [points so far, times] of the run being driven.
func run_of(id: int) -> Array:
	return _runs.get(id, [0.0, 1])

func note(id: int) -> Array:
	var r := run_of(id)
	if float(r[0]) <= 0.0:
		return [rules.points_text(points_of(id)), 0]
	return ["+%s  x%d" % [RedlineRewards.money(roundi(r[0])), r[1]], 1]

func host_tick(delta: float) -> void:
	super.host_tick(delta)
	if not go or over:
		return
	if is_nan(deadline):
		session.emit_event("arcade_clock", [race_time - delta + rules.time_s])
	if alive().is_empty():
		return
	for id: int in alive():
		var car := session.karts.get(id) as RedlineCar
		if car == null:
			continue
		if car.is_drifting() and car.grounded:
			host_drift(id, car.get_velocity().length(), absf(car.slip), delta)
		elif float(run_of(id)[0]) > 0.0:
			var s: Slide = _slides[id]
			s.pause += delta
			if s.pause >= rules.chain_s:
				_bank(id)
	if race_time >= deadline:
		for id: int in alive():
			_bank(id)
		host_stop_all()

func alive() -> Array:
	return _states.keys().filter(func(id: int) -> bool: return not bool(_states[id]["finished"]))

## `delta` seconds of sliding at `speed` m/s, `slip` rad sideways.
func host_drift(id: int, speed: float, slip: float, delta: float) -> void:
	var s: Slide = _slides[id]
	s.secs += delta
	s.pause = 0.0
	s.untold += delta
	var times := mini(rules.mult_max, 1 + int(s.secs / rules.mult_every_s))
	var r := run_of(id)
	var now: Array = [float(r[0]) + speed * delta * rules.points_per_m * (1.0 + slip / rules.slip_full), times]
	if _is_player(id) and (times != int(r[1]) or s.untold >= TELL_S):
		s.untold = 0.0
		session.emit_event("arcade_run", [id, now[0], now[1]])
	else:
		_runs[id] = now

func _is_player(id: int) -> bool:
	return session.owners.get(id, MatchSession.BOT_OWNER) != MatchSession.BOT_OWNER

func _bank(id: int) -> void:
	var r := run_of(id)
	if float(r[0]) > 0.0:
		_give(id, roundf(float(r[0]) * int(r[1])))
	_drop(id)

func _drop(id: int) -> void:
	_slides[id] = Slide.new()
	if _is_player(id):
		session.emit_event("arcade_run", [id, 0.0, 1])
	else:
		_runs[id] = [0.0, 1]

func host_reset(id: int, reason: String) -> void:
	_drop(id)
	super.host_reset(id, reason)

func apply_event(kind: String, a: Array) -> void:
	super.apply_event(kind, a)
	if kind == "arcade_run":
		_runs[int(a[0])] = [float(a[1]), int(a[2])]
