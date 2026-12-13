class_name TickTock
extends BaseMode
## Tick Tock (stretch): no crates, one permanent Tick Charge. Someone always holds it; ramming a
## rival passes it on; when it blows, the holder is smashed (the kart that passed it scores) and
## loses a life. A new charge lands on a random kart. Last kart running wins.

var _restart_left: float = 0.0
var _passer: int = -1  ## who handed the current charge to its holder (scores when it blows)
var _rng := RandomNumberGenerator.new()

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	super.setup(p_session, p_def, p_lives if p_lives > 0 else p_def.lives_default)
	_rng.seed = int(p_session.settings.get("seed", 1)) + 7
	_restart_left = def.tick_restart_delay

func crown_pays() -> bool:
	return false

func apply_event(kind: String, a: Array) -> void:
	match kind:
		"tick_pass":
			_passer = int(a[0])
		"tick_attach":
			_passer = int(a[1])
		_:
			super.apply_event(kind, a)

## The charge blew with no thrower: the kart that passed it on gets the point.
func host_on_smash(victim: int, attacker: int, revenge_flag: bool) -> void:
	if attacker < 0 and _passer >= 0 and _passer != victim and scores.has(_passer):
		attacker = _passer
	super.host_on_smash(victim, attacker, revenge_flag)

func host_tick(delta: float) -> void:
	super.host_tick(delta)
	if over or session.combat.tick_holder != -1:
		return
	_restart_left -= delta
	if _restart_left > 0.0:
		return
	var alive := session.combat.live_karts()
	if alive.is_empty():
		return
	_restart_left = def.tick_restart_delay
	session.combat.attach_tick(alive[_rng.randi_range(0, alive.size() - 1)], -1, session.tick)

## Bots: the holder chases the nearest rival to pass it on; everyone else keeps away from it.
func bot_goal(kart_id: int, pos: Vector3) -> Variant:
	var holder := session.combat.tick_holder
	if holder == -1:
		return null
	if holder == kart_id:
		var best := INF
		var goal: Variant = null
		for id in session.combat.live_karts():
			if id == kart_id:
				continue
			var p := session.combat.kart(id).get_kart_position()
			if pos.distance_to(p) < best:
				best = pos.distance_to(p)
				goal = p
		return goal
	var hp := session.combat.kart(holder).get_kart_position()
	if pos.distance_to(hp) > 18.0:
		return null
	var away := pos - hp
	away.y = 0.0
	return pos + away.normalized() * 15.0
