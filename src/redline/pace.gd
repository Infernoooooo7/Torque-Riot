class_name RedlinePace
extends Node
## Runs a full REDLINE field without a screen and measures it: lap times, spread, overtakes, wall hits,
## resets, side-by-side time and what the rivals cost. Used by tools/redline/pace.gd and the tests.

signal lap_done(kart_id: int, lap: int, time: float)

var session: MatchSession
var mode: RedlineMode
var laps: Dictionary = {}  ## kart_id -> Array of lap times
var overtakes: int = 0
var wall_hits: Dictionary = {}  ## kart_id -> hits of 3 m/s or more
var hard_hits: int = 0
var car_hits: int = 0
var scrape: Dictionary = {}  ## kart_id -> s against a wall
var resets: Array = []  ## [kart_id, reason, race time, track m]
var too_fast: float = 0.0  ## worst share over the bend's limit speed while on the road
var think_ms: float = 0.0  ## ms per tick for the whole field
var ticks: int = 0
var _order: Array = []

## `extra`: match settings (track, bots, bot_difficulty, race_laps, seed, redline_field...).
func start(extra: Dictionary) -> void:
	session = MatchSession.new()
	add_child(session)
	var settings := {"mode": Redline.MODE, "track": "proving_ground", "bots": 8, "seed": 11, "race_laps": 2, "weather": "clear",
		"bot_difficulty": "normal"}
	settings.merge(extra, true)
	session.setup(true, settings, extra.get("players", {}))
	mode = session.mode as RedlineMode
	session.event_applied.connect(_on_event)
	for id: int in session.karts:
		_watch(id)

func _watch(id: int) -> void:
	var car := session.karts[id] as RedlineCar
	laps[id] = []
	wall_hits[id] = 0
	scrape[id] = 0.0
	car.wall_hit.connect(func(v: float) -> void:
		if v >= 3.0:
			wall_hits[id] += 1
		if v >= RedlineMode.RULES.hard_wall:
			hard_hits += 1)
	car.car_hit.connect(func(_o: RedlineCar, v: float) -> void: car_hits += 1 if v > 2.0 else 0)

func _on_event(kind: String, a: Array) -> void:
	match kind:
		"race_lap":
			(laps[int(a[0])] as Array).append(float(a[2]))
			lap_done.emit(int(a[0]), int(a[1]), float(a[2]))
		"race_pos":
			for i in a.size():
				for j in range(i + 1, a.size()):
					if _order.find(a[i]) > _order.find(a[j]) and mode.race_time > 8.0:
						overtakes += 1
			_order = a.duplicate()
		"car_reset":
			var k := mode.traffic.slot(int(a[0]))
			resets.append([int(a[0]), str(a[1]), snappedf(mode.race_time, 0.1), roundi(mode.traffic.s[k])])

func _physics_process(delta: float) -> void:
	if session == null or not mode.go or mode.over:
		return
	ticks += 1
	for id: int in session.karts:
		var car := session.karts[id] as RedlineCar
		if car.wall_side != 0.0:
			scrape[id] += delta

## Time the rivals' thinking on its own (called between ticks; the frames are thrown away).
func time_thinking() -> float:
	var t0 := Time.get_ticks_usec()
	for id: int in session._bots:
		(session._bots[id] as BotDriver).think(session.karts[id], session.tick)
	return (Time.get_ticks_usec() - t0) / 1000.0

func finished() -> bool:
	return mode.over

func best_lap(id: int) -> float:
	var best := INF
	for t: float in laps[id]:
		best = minf(best, t)
	return best

func mean_lap() -> float:
	var sum := 0.0
	var n := 0
	for id: int in laps:
		for t: float in laps[id]:
			sum += t
			n += 1
	return sum / maxi(1, n)

func total(d: Dictionary) -> float:
	var t := 0.0
	for v: Variant in d.values():
		t += float(v)
	return t

func table() -> String:
	var out := ""
	var lead := 0.0
	for id: int in mode.positions():
		var r := mode.result_for(id)
		var car := session.karts[id] as RedlineCar
		var t := float(r.get("time", 0.0))
		if lead == 0.0:
			lead = t
		out += "%d. %-14s %-15s %4d  %s  best %6.2f  top %3.0f km/h  drift %4.0f m  near %d  nitro %2d  walls %2d (%.1f s)  resets %d%s\n" % [
			int(r.get("place", 0)), session.names[id], car.spec.id, car.stats.rating, ("%7.2f" % t) if t > 0.0 else "    DNF",
			float(r.get("best_lap", 0.0)), float(r.get("top_speed", 0.0)), float(r.get("drift_m", 0.0)), int(r.get("near_misses", 0)),
			int(r.get("nitro_uses", 0)), wall_hits[id], scrape[id], int(r.get("resets", 0)), "  clean" if r.get("clean", false) else ""]
	return out
