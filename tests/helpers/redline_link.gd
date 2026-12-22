class_name RedlineLink
extends Node
## A REDLINE host and one client in one process, joined by queues instead of a socket: snapshots and
## inputs arrive `delay` ticks late, give or take, and some are lost. For measuring what the client
## shows; that it also works between processes is what scripts/run_lan_test.sh --scenario redline checks.

const CLIENT_PEER := 1  ## what multiplayer.get_unique_id() says without a network

var host: MatchSession
var client: MatchSession
var delay: float = 2.0  ## ticks each way
var jitter: float = 0.0  ## ticks more, at random
var loss: float = 0.0
var driver: Callable  ## (tick) -> InputFrame: the client player's thumbs
var old_view: bool = false  ## show it the kart modes' way
var truth: Array[Dictionary] = []  ## per host tick: {"tick", "seq" (applied in the step before), kart_id: [pos, vel, heading]}
var shows: Array[Dictionary] = []  ## per client tick: {"at" (host tick shown), "seq", kart_id: [pos, vel, heading]}
var seq: int = 0
var _down: Array = []
var _up: Array = []
var _rng := RandomNumberGenerator.new()
var _applied: int = 0
var _clock: int = 0

func start(settings: Dictionary, look: Dictionary) -> void:
	_rng.seed = 5
	var all := {"mode": Redline.MODE, "track": "proving_ground", "bots": 3, "seed": 21, "race_laps": 3, "weather": "clear", "bot_difficulty": "normal"}
	all.merge(settings, true)
	host = MatchSession.new()
	add_child(host)
	host.setup(true, all, {77: {"name": "Far away", "look": {RedlineCars.LOOK_KEY: look}}})
	client = MatchSession.new()
	add_child(client)
	client.setup(false, all)
	client.set_physics_process(false)
	for id: int in host.karts:
		var k := host.karts[id] as Kart
		client.client_spawn(id, CLIENT_PEER if host.owners[id] == 77 else 0, host.names[id], k.position, k.heading, host.looks[id])
	host.event_applied.connect(func(kind: String, a: Array) -> void: _down.append([_clock + ceili(delay + jitter), 1, kind, a.duplicate(true)]))
	process_physics_priority = -10  # before both sessions

func _physics_process(_d: float) -> void:
	if host == null:
		return
	_clock += 1
	host._last_heard_ms[77] = Time.get_ticks_msec()
	# --- the host's truth: what its cars look like now, before this tick
	var t := {"tick": host.tick + 1, "seq": _applied}
	for id: int in host.karts:
		var k := host.karts[id] as RedlineCar
		t[id] = [k.get_kart_position(), k._sent - k._carry, k.heading]
	truth.append(t)
	for m: Array in _due(_up):
		host.host_receive_input(77, client.local_kart_id, m[2])
	_applied = int(host._last_seq.get(client.local_kart_id, 0))
	if (host.tick + 1) % NetConstants.SNAPSHOT_EVERY_TICKS == 0 and _rng.randf() >= loss:
		var s := host.build_snapshot()
		s.tick = host.tick + 1
		_down.append([_clock + _late(), 0, s.encode()])
	for k: RedlineCar in client.karts.values():  # both worlds are in one place here: keep the cars apart
		if not k.predicted:
			k.ball.collision_layer = 0
			k.ball.collision_mask = 0
	# --- the client
	for m: Array in _due(_down):
		if int(m[1]) == 1:
			client.on_event(m[2], m[3])
		else:
			client.client_snapshot(m[2])
	client.tick += 1
	seq += 1
	var f: InputFrame = driver.call(seq) if driver.is_valid() else InputFrame.make(1.0)
	f.seq = seq
	f.tick = seq
	if _rng.randf() >= loss:
		_up.append([_clock + _late(), 0, f.to_array()])
	_record()
	client.net_view.tick(f)
	client.mode.client_tick(_d)

## What was on the client's screen at the end of its last tick.
func _record() -> void:
	var v := client.net_view
	var r := {"at": v.shown, "seq": seq - 1}
	for id: int in client.karts:
		var k := client.karts[id] as RedlineCar
		r[id] = [k.get_kart_position(), k.get_velocity(), k.heading]
	shows.append(r)

func _late() -> int:
	return maxi(1, roundi(delay + _rng.randf() * jitter))

func _due(q: Array) -> Array:
	var out: Array = []
	for i in range(q.size() - 1, -1, -1):
		if int(q[i][0]) <= _clock:
			out.push_front(q[i])
			q.remove_at(i)
	return out

## The host's car at a (fractional) host tick: [pos, vel, heading], or [].
func host_at(id: int, tick: float) -> Array:
	var i := tick - float(truth[0]["tick"])
	if i < 0.0 or i >= truth.size() - 1:
		return []
	var a: Array = truth[int(i)][id]
	var b: Array = truth[int(i) + 1][id]
	var u := i - floorf(i)
	return [(a[0] as Vector3).lerp(b[0], u), (a[1] as Vector3).lerp(b[1], u), lerp_angle(a[2], b[2], u)]

## Errors of the picture since `from` (index into shows): {"other": worst, "other_mean", "other_shake", ...}, m.
func measure(from: int) -> Dictionary:
	var me := client.local_kart_id
	var out := {"other": 0.0, "other_mean": 0.0, "own_side": 0.0, "own_side_mean": 0.0, "own": 0.0, "shake": 0.0, "own_shake": 0.0}
	var n := 0
	var m := 0
	for i in range(from, shows.size()):
		var s := shows[i]
		for id: int in client.karts:
			var was: Array = shows[i - 1][id]
			var now: Array = s[id]
			# A smooth car moves its own velocity's worth between two frames.
			var bump := ((now[0] as Vector3) - (was[0] as Vector3) - ((now[1] as Vector3) + (was[1] as Vector3)) * 0.5 / 60.0).length()
			var h := host_at(id, float(s["at"]))
			if h.is_empty():
				continue
			var off := (now[0] as Vector3) - (h[0] as Vector3)
			if id == me:
				var side := (off - (h[1] as Vector3).normalized() * off.dot((h[1] as Vector3).normalized())).length()
				out["own"] = maxf(out["own"], off.length())
				out["own_side"] = maxf(out["own_side"], side)
				out["own_side_mean"] += side
				out["own_shake"] = maxf(out["own_shake"], bump)
				m += 1
			else:
				out["other"] = maxf(out["other"], off.length())
				out["other_mean"] += off.length()
				out["shake"] = maxf(out["shake"], bump)
				n += 1
	out["other_mean"] /= maxi(1, n)
	out["own_side_mean"] /= maxi(1, m)
	return out
