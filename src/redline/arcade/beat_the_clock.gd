class_name RedlineBeatTheClock
extends RedlineArcadeMode
## Beat the Clock: alone, with seconds to live. Every gate buys time for the next stretch, worked out
## from what this car could do there, and buys a little less each time. Points are gates; gold, silver
## and bronze take first, second and third place's money.

const NO_MEDAL_PLACE := 4

var _ideal: PackedFloat32Array = []  ## s this car would need to reach each gate from the one before

func status(id: int) -> String:
	if gates.is_empty() or not session.karts.has(id):
		return "NEXT GATE"
	var path := track().path
	var s := path.dist_of(path.closest((session.karts[id] as Kart).get_kart_position(), int(state(id).get("hint", -1))))
	return "NEXT GATE %d m" % maxi(0, roundi(_along(s, gates[roundi(points_of(id)) % gates.size()])))

func note(id: int) -> Array:
	var got := rules.medal(roundi(points_of(id)))
	if got >= rules.medals.size():
		return ["GOLD", 1]
	return ["%s AT %d" % [RedlineArcade.MEDALS[got + 1].to_upper(), rules.medals[got]], 0]

func host_tick(delta: float) -> void:
	super.host_tick(delta)
	if not go or over:
		return
	if is_nan(deadline):
		session.emit_event("arcade_clock", [race_time - delta + rules.start_s])
	if race_time >= deadline and _grace_left < 0.0:
		host_stop_all()

func host_gate(id: int, gate: int, _speed: float) -> void:
	if _ideal.is_empty():
		_ideal = _times(session.karts[id] as RedlineCar)
	var slack := maxf(0.0, rules.slack_from - rules.slack_step * (int(_passed[id]) - 1))
	session.emit_event("arcade_clock", [deadline + _ideal[(gate + 1) % gates.size()] * slack])
	_give(id, 1.0, gate)

func _times(car: RedlineCar) -> PackedFloat32Array:
	var line := traffic.line
	var v := line.speeds(car, RedlineDriver.DRIVING.brake_use)
	var out := PackedFloat32Array()
	for g in gates.size():
		var from := track().path.index_at(gates[posmod(g - 1, gates.size())])
		var to := track().path.index_at(gates[g])
		var t := 0.0
		for i in range(from, to if to > from else to + line.count):
			t += line.step / minf(v[i % line.count], car.stats.top_speed)
		out.append(t)
	return out

func _rank(id: int) -> int:
	return NO_MEDAL_PLACE - rules.medal(roundi(points_of(id)))

func _result(id: int, t: Tally) -> Dictionary:
	var r := super._result(id, t)
	r["place_label"] = RedlineArcade.MEDALS[rules.medal(roundi(points_of(id)))]
	return r
