class_name RedlineStuntRun
extends RedlineArcadeMode
## Stunt Run (2.2): so many seconds, more ramps on the road, points for every turn in the air. Each trick
## landed raises the multiplier for the next ones; a crash, or too long on the ground, starts it over.
## Event: "arcade_chain" [id, times, race time it lapses].

var _chains: Dictionary = {}  ## kart_id -> [times, lapses at], on every peer

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	super.setup(p_session, p_def, p_lives)
	var t := track() as RedlineTrack
	if t != null and t.is_3d():
		RedlineRamps.build(t, true)

func add_kart(kart_id: int) -> void:
	super.add_kart(kart_id)
	_chains[kart_id] = [1, 0.0]
	if not session.is_host:
		return
	var car := session.karts[kart_id] as RedlineCar
	car.stunt_landed.connect(func(kind: int, turns: int) -> void: host_trick(kart_id, kind, turns))
	car.wall_hit.connect(func(speed: float) -> void:
		if speed >= rules.loses_at and times_of(kart_id) > 1:
			_chain(kart_id, 1))

func remove_kart(kart_id: int) -> void:
	_chains.erase(kart_id)
	super.remove_kart(kart_id)

func times_of(id: int) -> int:
	return int((_chains.get(id, [1, 0.0]) as Array)[0])

func note(id: int) -> Array:
	var n := times_of(id)
	var total := rules.points_text(points_of(id))
	return [total if n <= 1 else "%s  x%d" % [total, n], 0 if n <= 1 else 1]

## A trick came down on its wheels. A double is worth more than two singles.
func host_trick(id: int, kind: int, turns: int) -> void:
	if not go or over or not _states.has(id) or bool(_states[id]["finished"]):
		return
	var one := rules.roll_points if kind == RedlineCar.STUNT_ROLL else rules.spin_points
	_give(id, one * turns * (turns + 1) * 0.5 * times_of(id))
	_chain(id, mini(rules.mult_max, times_of(id) + 1))

func _chain(id: int, times: int) -> void:
	session.emit_event("arcade_chain", [id, times, race_time + rules.chain_s])

func host_tick(delta: float) -> void:
	super.host_tick(delta)
	if not go or over:
		return
	if is_nan(deadline):
		session.emit_event("arcade_clock", [race_time - delta + rules.time_s])
	for id: int in _chains:
		if times_of(id) > 1 and race_time >= float(_chains[id][1]):
			_chain(id, 1)
	if race_time >= deadline and _states.values().any(func(st: Dictionary) -> bool: return not bool(st["finished"])):
		host_stop_all()

func apply_event(kind: String, a: Array) -> void:
	super.apply_event(kind, a)
	if kind == "arcade_chain":
		_chains[int(a[0])] = [int(a[1]), float(a[2])]
