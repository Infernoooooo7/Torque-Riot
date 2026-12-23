class_name RedlineKnockout
extends RedlineArcadeMode
## Knockout: every few seconds the last car on the road is out, until one is left. Points are the cars
## you outlasted.

var _out: Dictionary = {}  ## kart_id -> race time it was knocked out

func alive() -> Array:
	return _states.keys().filter(func(id: int) -> bool: return not bool(_states[id]["finished"]))

func status(_id: int) -> String:
	return "%d CARS LEFT" % maxi(1, alive().size())

func note(id: int) -> Array:
	var left := alive()
	if left.size() > 1 and _order.filter(func(o: int) -> bool: return left.has(o)).back() == id:
		return ["YOU ARE LAST", -1]
	return ["LAST CAR GOES OUT", 0]

func rival_note(_id: int) -> String:
	return ""

func by_road() -> bool:
	return true

func finish_text(id: int) -> String:
	return "KNOCKED OUT" if _out.has(id) else "LAST CAR DRIVING"

func input_locked(kart_id: int) -> bool:
	return super.input_locked(kart_id) or _out.has(kart_id)

## A car that is out rolls to a stop; only the winner gets a lap of honour.
func autopilot(kart_id: int) -> bool:
	return super.autopilot(kart_id) and not _out.has(kart_id)

func host_tick(delta: float) -> void:
	super.host_tick(delta)
	if not go or over:
		return
	if is_nan(deadline):
		session.emit_event("arcade_clock", [race_time - delta + rules.first_out_s])
	for id: int in _out:
		if race_time - float(_out[id]) >= rules.gone_after_s and session.karts.has(id) and not (session.karts[id] as Kart).disabled:
			session.emit_event("arcade_gone", [id])
	if race_time < deadline or alive().size() < 2:
		return
	var left := alive()
	var last: int = _compute_order()[left.size() - 1]
	for id: int in left:
		if id != last:
			_give(id, 1.0)
	session.emit_event("arcade_out", [last])
	session.emit_event("race_finish", [last, left.size(), race_time])
	session.emit_event("arcade_clock", [deadline + rules.out_every_s])
	if left.size() == 2:
		host_stop_all()

## Whoever is still in by the road, then the others, the last one out first.
func _compute_order() -> Array:
	var ids: Array = _states.keys()
	ids.sort_custom(func(a: int, b: int) -> bool:
		var oa := float(_out.get(a, INF))
		var ob := float(_out.get(b, INF))
		if oa != ob:
			return oa > ob
		var pa := progress(a)
		var pb := progress(b)
		return pa > pb or (pa == pb and a < b))
	return ids

func _look_after(id: int, k: int, t: Tally, delta: float) -> void:
	if not _out.has(id):
		super._look_after(id, k, t, delta)

func apply_event(kind: String, a: Array) -> void:
	if kind == "arcade_out":  # before race_finish, which works out this car's result
		_out[int(a[0])] = race_time
		if session.karts.has(int(a[0])):
			(session.karts[int(a[0])] as RedlineCar).set_ghost(true)
	elif kind == "arcade_gone" and session.karts.has(int(a[0])):
		(session.karts[int(a[0])] as Kart).set_disabled(true)
	super.apply_event(kind, a)
