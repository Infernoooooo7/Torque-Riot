class_name RedlineLanProbe
extends Node
## LAN test only (LanTestAgent, --probe=from:to): writes down where every car is each tick, on the host
## the truth and on a client what is shown, so tests/net/check_lan.py can say how far apart they are.

var session: MatchSession
var from: float = 0.0  ## s of race time
var to: float = 0.0
var rows: Array = []  ## host: [tick, {id: [x, y, z, input used]}]; client: [host tick shown, input sent, {id: [x, y, z, at]}]
var tanks: Dictionary = {}  ## kart_id -> [lowest, highest tank seen]
var nitro: Dictionary = {}  ## kart_id -> ticks the nitro was seen burning
var _used: Dictionary = {}
var _sent: int = 0
var _next: int = 0

func setup(p_session: MatchSession, window: String) -> void:
	session = p_session
	from = window.get_slice(":", 0).to_float()
	to = window.get_slice(":", 1).to_float()
	process_physics_priority = -100  # before the session: everything as the last tick left it

## The input this machine sends in the coming tick.
func sending(f: InputFrame) -> void:
	_next = f.seq

func _physics_process(_delta: float) -> void:
	if session == null or not is_instance_valid(session) or not session.mode is RaceMode:
		return
	var race := session.mode as RaceMode
	if race.go and race.race_time >= from and race.race_time <= to:
		var cars := {}
		for id: int in session.karts:
			var c := session.karts[id] as RedlineCar
			var p := c.get_kart_position()
			var extra: float = float(_used.get(id, 0)) if session.is_host else _shown_at(id)
			cars[id] = [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001), snappedf(p.z, 0.0001), extra]
			var t: Array = tanks.get(id, [1.0, 0.0])
			tanks[id] = [minf(t[0], c.nitro), maxf(t[1], c.nitro)]
			nitro[id] = int(nitro.get(id, 0)) + (1 if c.nitro_active else 0)
		rows.append([session.tick + 1, cars] if session.is_host else [_sent, cars])
	_sent = _next
	if session.is_host:
		_used = session._last_seq.duplicate()

## The host tick a car on this screen stands at.
func _shown_at(id: int) -> float:
	if session.net_view != null:
		return session.net_view.shown
	var i: SnapshotInterpolator = session._interps.get(id)
	if i == null:
		return -1.0
	return (Time.get_ticks_msec() + session._clock_offset_ms - i.delay_ms) * NetConstants.TICK_RATE / 1000.0

func result() -> Dictionary:
	var out := {"rows": rows, "tanks": tanks, "nitro": nitro}
	if session != null and is_instance_valid(session) and session.net_view != null:
		out["set_back"] = session.net_view.snaps
	return out
