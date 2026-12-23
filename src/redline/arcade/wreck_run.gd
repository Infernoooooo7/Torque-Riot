class_name RedlineWreckRun
extends RedlineArcadeMode
## Wreck Run (2.4): so many seconds, points for every car you wreck. Each one soon after the last counts
## for more; getting wrecked yourself ends the chain. Tanks fill by themselves, and the rivals hunt.
## Event: "arcade_chain" [id, times, race time it lapses].

var _chains: Dictionary = {}  ## kart_id -> [times, lapses at], on every peer

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	super.setup(p_session, p_def, p_lives)
	wreck_ease = rules.wreck_ease

func add_kart(kart_id: int) -> void:
	super.add_kart(kart_id)
	_chains[kart_id] = [1, 0.0]

func remove_kart(kart_id: int) -> void:
	_chains.erase(kart_id)
	super.remove_kart(kart_id)

func times_of(id: int) -> int:
	return int((_chains.get(id, [1, 0.0]) as Array)[0])

func note(id: int) -> Array:
	var n := times_of(id)
	var total := rules.points_text(points_of(id))
	return [total if n <= 1 else "%s  x%d" % [total, n], 0 if n <= 1 else 1]

func host_wreck(wrecker: int, victim: int) -> void:
	if not go or over:
		return
	if times_of(victim) > 1:
		_chain(victim, 1)
	if _states.has(wrecker) and not bool(_states[wrecker]["finished"]):
		_give(wrecker, rules.wreck_points * times_of(wrecker))
		_chain(wrecker, mini(rules.mult_max, times_of(wrecker) + 1))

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
		var car := session.karts.get(id) as RedlineCar
		if car != null and not car.nitro_active:
			car.nitro = minf(1.0, car.nitro + rules.tank_per_s * delta)
	if race_time >= deadline and _states.values().any(func(st: Dictionary) -> bool: return not bool(st["finished"])):
		host_stop_all()

func apply_event(kind: String, a: Array) -> void:
	super.apply_event(kind, a)
	if kind == "arcade_chain":
		_chains[int(a[0])] = [int(a[1]), float(a[2])]
