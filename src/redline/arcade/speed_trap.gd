class_name RedlineSpeedTrap
extends RedlineArcadeMode
## Speed Trap: cameras over the fast parts add up your km/h; the biggest total wins, wherever you finish.

func total_gates() -> int:
	return gates.size() * rules.laps

func status(id: int) -> String:
	var laps := int(state(id).get("laps", 0))
	return "LAP %d/%d" % [clampi(laps + 1, 1, rules.laps), rules.laps]

func note(id: int) -> Array:
	return ["TOTAL %s" % rules.points_text(points_of(id)), 0]

func finish_text(_id: int) -> String:
	return "FINISHED"

func host_gate(id: int, gate: int, speed: float) -> void:
	if int(_passed[id]) <= total_gates():
		_give(id, maxf(0.0, speed * KMH), gate)

## Cars still on the road are judged by what they are heading for: the cameras they have left at the
## average they have shown. At the end only rivals get that; a player gets what they drove.
func standing_points(id: int) -> float:
	var n := int(_passed.get(id, 0))
	if n == 0 or n >= total_gates():
		return points_of(id)
	return points_of(id) / n * total_gates()

func host_end() -> void:
	if over:
		return
	for id: int in _states:
		var n := int(_passed[id])
		if n > 0 and n < total_gates():
			if session.owners.get(id, MatchSession.BOT_OWNER) == MatchSession.BOT_OWNER:
				_give(id, points_of(id) / n * (total_gates() - n))
			_passed[id] = total_gates()
	super.host_end()
