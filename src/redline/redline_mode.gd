class_name RedlineMode
extends RaceMode
## REDLINE race rules (docs/redline/CONTRACT.md, "Rivals and rules"): RaceMode's laps, gates, order and
## finish at full-size speeds, no weapons. Adds the launch, putting cars back on the road, wrong-way
## calls, and the results: measured by the host, sent as events, the same on every phone.
## Events: "car_launch" [id, m/s], "car_reset" [id, reason], "car_ghost" [id, on], "wrong_way" [id, on], "car_stunt" [id, kind, dir, turns, s],
## "car_nitro" [id, strength], "car_wreck" [victim, wrecker, side], "race_result" [id, {...}],
## "civ_clock" [tick of GO], "civ_hit" [id, RedlineCivilians.pack()...], "civ_back" [car].

const RULES: RedlineRaceRules = preload("res://data/redline/race_rules.tres")
const KMH := 3.6
const GAIN_START := &"start"
## Why a car was set back (car_reset).
const OUT := "out"
const STUCK := "stuck"
const FLIPPED := "flipped"
const AIRBORNE := "air"
const LOST := "wrong_way"
const ASKED := "asked"
const WRECKED := "wrecked"
const BACK_EVERY := 1.0  ## s between looks for hit cars that may drive again
const RESET_LANES: Array[float] = [0.0, 1.0, -1.0, 2.0, -2.0]

var traffic: RedlineTraffic  ## host: where everybody is this tick (shared with the rivals)
var civilians: RedlineCivilians  ## ordinary traffic, null = none
var results: Dictionary = {}  ## kart_id -> the finished numbers, on every peer
var ghosts: Dictionary = {}  ## kart_id -> s since it was set back
var wrong_way: Dictionary = {}  ## kart_id -> true while driving the wrong way
var resets: Dictionary = {}  ## kart_id -> times set back this race
var wreck_ease: float = 1.0  ## an arcade game may ask for less than RULES.wreck_closing
var _seen: Dictionary = {}  ## host: kart_id -> Tally
var _go_tick: int = -1  ## host tick of GO, as a phone was told
var _back_in: float = 0.0
var _street_view: RedlineCivilianView

## What the host measures while a car races.
class Tally:
	var top: float = 0.0  ## m/s
	var drift_m: float = 0.0
	var near: int = 0
	var air: float = 0.0
	var nitro: int = 0
	var clean: bool = true
	var hits: int = 0
	var tricks: int = 0  ## turns landed
	var wrecks: int = 0  ## others wrecked
	var stuck: float = 0.0
	var over: float = 0.0
	var wrong: float = 0.0
	var hold: float = 0.0
	var since_reset: float = INF
	var done: bool = false

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	super.setup(p_session, p_def, p_lives)
	if track() != null:
		traffic = RedlineTraffic.new(RedlineRaceLine.of(track()))
		var amount := RedlineCivilians.wanted(session.settings)
		if amount > 0:
			civilians = RedlineCivilians.new(track(), amount, int(session.settings.get("seed", 0)))
			civilians.time = -countdown_left
			if GreyboxArena.wants_dressing():
				_street_view = RedlineCivilianView.new()
				_street_view.setup(civilians, track() as RedlineTrack)
				track().add_child(_street_view)

func fire_locked(_kart_id: int) -> bool:
	return true  # Fire is nitro here; RedlineCar reads it from the InputFrame

func add_kart(kart_id: int) -> void:
	super.add_kart(kart_id)
	resets[kart_id] = 0
	var car := session.karts[kart_id] as RedlineCar
	car.civilians = civilians
	if not session.is_host:
		return
	var t := Tally.new()
	_seen[kart_id] = t
	car.civilian_hit.connect(func(which: int, hit: RedlineCivilians.Hit, _closing: float, wrecks: bool) -> void:
		session.emit_event("civ_hit", [kart_id] + RedlineCivilians.pack(which, hit))
		if wrecks and go and not over and not t.done:
			session.emit_event("car_wreck", [kart_id, -1, -signi(hit.flips)]))
	car.near_miss.connect(func(_o: RedlineCar) -> void: t.near += 0 if t.done or not go else 1)
	car.nitro_started.connect(func() -> void: t.nitro += 0 if t.done else 1)
	car.stunt_started.connect(func(kind: int, dir: int, turns: int, secs: float) -> void:
		session.emit_event("car_stunt", [kart_id, kind, dir, turns, secs]))
	car.nitro_leveled.connect(func(level: int) -> void: session.emit_event("car_nitro", [kart_id, level]))
	car.car_hit.connect(func(other: RedlineCar, closing: float) -> void:
		if other != null:
			_meet(car, other, closing))
	car.stunt_landed.connect(func(_kind: int, turns: int) -> void: t.tricks += 0 if t.done else turns)
	car.wall_hit.connect(func(speed: float) -> void:
		if speed >= RULES.hard_wall and not t.done and not car.is_wrecked():
			t.clean = false
			t.hits += 1)

func remove_kart(kart_id: int) -> void:
	if civilians != null and session.karts.has(kart_id):
		civilians.forget(session.karts[kart_id] as RedlineCar)
	_seen.erase(kart_id)
	ghosts.erase(kart_id)
	wrong_way.erase(kart_id)
	resets.erase(kart_id)
	super.remove_kart(kart_id)

# ------------------------------------------------------------------ slipstream: the car knows

func draft_target(kart_id: int) -> int:
	var car := session.karts.get(kart_id) as RedlineCar
	if car == null or car.draft_car == null:
		return -1
	for id: int in session.karts:
		if session.karts[id] == car.draft_car:
			return id
	return -1

func drafting(kart_id: int) -> bool:
	var car := session.karts.get(kart_id) as RedlineCar
	return car != null and car.drafting

# ------------------------------------------------------------------ the start

## Everybody on the gas leaves rolling; the timed ones (RaceMode's rocket rule) faster and with nitro.
## A rival behind a player who hasn't pressed yet doesn't leap into their boot.
func _judge_starts() -> void:
	traffic.update(session, session.tick)
	var asleep: Array[int] = []
	for id: int in session.karts:
		if session.owners.get(id, MatchSession.BOT_OWNER) != MatchSession.BOT_OWNER and not _press_left.has(id):
			asleep.append(id)
	for id: int in session.karts:
		var bot: bool = session.owners.get(id, MatchSession.BOT_OWNER) == MatchSession.BOT_OWNER
		if bot and _behind_any(id, asleep) or asleep.has(id):
			continue
		if bot and session.bot_rockets(id) or not bot and float(_press_left[id]) <= def.race_rocket_window:
			session.emit_event("race_rocket", [id])
		elif bot:
			session.emit_event("car_launch", [id, RULES.launch_speed])
		else:
			session.emit_event("race_wheelspin", [id])
	_press_left.clear()

func _behind_any(id: int, others: Array[int]) -> bool:
	var me := traffic.slot(id)
	for o in others:
		var k := traffic.slot(o)
		var gap := traffic.ahead(me, k)
		if gap > 0.0 and gap < RULES.launch_clear and absf(traffic.lat[k] - traffic.lat[me]) < RedlineCar.HANDLING.hull_width:
			return true
	return false

## Bring a car up to this speed where it is simulated: on the host, and for the player's own car also
## on their phone, so the picture doesn't wait for the host's.
func _launch(id: int, speed: float) -> void:
	var car := session.karts.get(id) as RedlineCar
	if car != null and not car.remote and not car.disabled:
		car.push(car.forward_dir() * maxf(0.0, speed - car.get_speed()))

# ------------------------------------------------------------------ ordinary traffic

func host_tick(delta: float) -> void:
	_run_street(delta)
	super.host_tick(delta)

func client_tick(delta: float) -> void:
	_run_street(delta)
	super.client_tick(delta)

## The street's clock: ticks since GO. A phone counts the host's ticks as they are shown.
func _run_street(delta: float) -> void:
	if civilians == null:
		return
	civilians.time += delta
	if not session.is_host:
		civilians.settle()
		if _go_tick >= 0 and session.net_view != null and session.net_view.shown >= 0.0:
			civilians.time = (session.net_view.shown - _go_tick) * delta
		return
	_back_in -= delta
	if _back_in <= 0.0 and traffic != null:
		_back_in = BACK_EVERY
		for i in civilians.ready_again(traffic.s):
			session.emit_event("civ_back", [i])

# ------------------------------------------------------------------ host, every tick

func host_track(delta: float) -> void:
	super.host_track(delta)
	if track() == null or traffic == null:
		return
	traffic.update(session, session.tick)
	if not go or over:
		return
	for k in traffic.ids.size():
		var id := traffic.ids[k]
		var t: Tally = _seen.get(id)
		if t != null and _states.has(id):
			_measure(id, k, t, delta)
			_look_after(id, k, t, delta)

func _measure(id: int, k: int, t: Tally, delta: float) -> void:
	if t.done:
		return
	var car := traffic.cars[k]
	var v := car.get_velocity().length()
	t.top = maxf(t.top, v)
	if car.is_drifting() and car.grounded:
		t.drift_m += v * delta
	if car.air_time >= RULES.air_min:
		t.air += delta if t.air > 0.0 and car.air_time > RULES.air_min + delta else car.air_time

## Cars that can't race on by themselves are set back; the wrong way is called.
func _look_after(id: int, k: int, t: Tally, delta: float) -> void:
	var r := RULES
	var car := traffic.cars[k]
	t.since_reset += delta
	if car.is_wrecked():
		if car.wreck_time >= r.wreck_s:
			host_reset(id, WRECKED)
		return
	if car.nitro_level == RedlineCar.BLAST or r.whirl_wrecks and car.stunt == RedlineCar.STUNT_WHIRL:
		for other: RedlineCar in car.touching():
			_meet(car, other, 0.0)
	if ghosts.has(id):
		ghosts[id] = float(ghosts[id]) + delta
		if float(ghosts[id]) >= r.ghost_s and (float(ghosts[id]) >= r.ghost_max_s or _alone(k)):
			session.emit_event("car_ghost", [id, false])
	var inp := car.get_input()
	var pushing := absf(inp.throttle) > 0.3
	t.stuck = t.stuck + delta if pushing and absf(car.get_speed()) < r.stuck_speed else 0.0
	t.over = t.over + delta if car.visual_up().y < r.over_up else 0.0
	t.wrong = t.wrong + delta if traffic.speed[k] < -r.wrong_speed else 0.0
	t.hold = t.hold + delta if inp.rear_modifier else 0.0
	var wrong := t.wrong >= r.wrong_s
	if wrong != wrong_way.has(id):
		session.emit_event("wrong_way", [id, wrong])
	var bot: bool = session.owners.get(id, MatchSession.BOT_OWNER) == MatchSession.BOT_OWNER
	if _is_out(car, k):
		host_reset(id, OUT)
	elif t.stuck >= r.stuck_s:
		host_reset(id, STUCK)
	elif t.over >= r.over_s:
		host_reset(id, FLIPPED)
	elif car.air_time >= r.air_max_s:
		host_reset(id, AIRBORNE)
	elif bot and t.wrong >= r.wrong_bot_s:
		host_reset(id, LOST)
	elif t.hold >= r.hold_s and t.since_reset >= r.again_s:
		host_reset(id, ASKED)

## Two cars touched, `closing` m/s: the stronger nitro (or the spinning one) may wreck the other.
func _meet(car: RedlineCar, other: RedlineCar, closing: float) -> void:
	if not go or over or car.is_wrecked() or other.is_wrecked() or strength(other) >= strength(car) \
			or closing < RULES.wreck_closing[strength(car)] * wreck_ease:
		return
	var a := traffic.cars.find(car)
	var b := traffic.cars.find(other)
	if a < 0 or b < 0:
		return
	var id := traffic.ids[a]
	var victim := traffic.ids[b]
	if ghosts.has(id) or ghosts.has(victim) or not _seen.has(victim) or (_seen[victim] as Tally).done or (_seen[id] as Tally).done:
		return
	(_seen[id] as Tally).wrecks += 1
	var side := (other.get_kart_position() - car.get_kart_position()).dot(car.forward_dir().cross(Vector3.UP))
	session.emit_event("car_wreck", [victim, id, 1 if side >= 0.0 else -1])
	car.add_nitro(RULES.wreck_nitro, RedlineCar.GAIN_WRECK)
	host_wreck(id, victim)

func host_wreck(_wrecker: int, _victim: int) -> void:
	pass

## How hard this car hits: its nitro's strength; spinning on the road counts as a blast.
static func strength(car: RedlineCar) -> int:
	return RedlineCar.BLAST if RULES.whirl_wrecks and car.stunt == RedlineCar.STUNT_WHIRL else car.nitro_level

func _is_out(car: RedlineCar, k: int) -> bool:
	var t := track()
	var p := car.get_kart_position()
	var i := traffic.idx[k]
	if t.has_method(&"is_out"):
		return bool(t.call(&"is_out", p, i))
	return p.y < t.path.positions[i].y - RULES.below or t.wall_gap(p, i) < -RULES.outside

func _alone(k: int) -> bool:
	var p := traffic.cars[k].get_kart_position()
	for o in traffic.cars.size():
		if o != k and not traffic.cars[o].disabled and traffic.cars[o].get_kart_position().distance_to(p) < RULES.ghost_clear:
			return false
	return civilians == null or civilians.gap_at(traffic.s[k], traffic.lat[k]) > RULES.ghost_clear

## Set a car back on the road where it left it, rolling, untouchable for a moment. Also what the reset
## button does (InputFrame.rear_modifier held; nobody has a rear gun here).
func host_reset(id: int, reason: String) -> void:
	var k := traffic.slot(id)
	if not session.is_host or k < 0 or over:
		return
	var t: Tally = _seen[id]
	t.since_reset = 0.0
	t.stuck = 0.0
	t.over = 0.0
	t.wrong = 0.0
	t.hold = 0.0
	t.clean = t.clean and (t.done or reason == WRECKED)
	_set_down(id, k, track().path.dists[traffic.idx[k]] - RULES.reset_back)
	session.emit_event("car_reset", [id, reason])

## On the road `s` m from the start line, in the first lane that is free, a ghost until it stands clear.
func _set_down(id: int, k: int, s: float) -> void:
	var path := track().path
	var i := path.index_at(s)
	var line := traffic.line
	var lane := line.offsets[i]
	for step: float in RESET_LANES:
		var x := clampf(line.offsets[i] + step * RULES.reset_lane, -line.half[i], line.half[i])
		if _lane_free(k, s, x):
			lane = x
			break
	var across := path.right_at(i)
	if path.has_method(&"across_at"):
		across = path.call(&"across_at", i)
	session.emit_event("respawn", [id, path.positions[i] + across * lane, path.heading_at(path.dists[i])])
	session.emit_event("car_ghost", [id, true])

func _lane_free(me: int, s: float, x: float) -> bool:
	var length := track().path.length
	for o in traffic.ids.size():
		if o == me:
			continue
		var gap := fposmod(traffic.s[o] - s + length * 0.5, length) - length * 0.5
		if absf(gap) < RULES.reset_clear and absf(traffic.lat[o] - x) < RULES.reset_lane * 0.75:
			return false
	return civilians == null or civilians.gap_at(s, x) > RULES.reset_clear

# ------------------------------------------------------------------ results

func _finish_tally(id: int) -> void:
	var t: Tally = _seen.get(id)
	if t == null or t.done:
		return
	t.done = true
	session.emit_event("race_result", [id, _result(id, t)])

func _result(id: int, t: Tally) -> Dictionary:
	var st: Dictionary = _states.get(id, {})
	var finished := bool(st.get("finished", false))
	return {"place": finish_place(id) if finished else place_of(id), "finished": finished,
		"time": float(st.get("finish_time", 0.0)) if finished else 0.0, "best_lap": float(st.get("best_lap", 0.0)),
		"top_speed": t.top * KMH, "drift_m": t.drift_m, "near_misses": t.near, "air_s": t.air,
		"nitro_uses": t.nitro, "clean": t.clean, "wall_hits": t.hits, "tricks": t.tricks, "wrecks": t.wrecks, "resets": int(resets.get(id, 0))}

## A car's race in numbers (top_speed in km/h; time 0 and finished false = did not finish). The host can
## ask any time; clients have it from the moment the car crosses the line, {} before.
func result_for(kart_id: int) -> Dictionary:
	if results.has(kart_id):
		return results[kart_id]
	if session.is_host and _seen.has(kart_id):
		return _result(kart_id, _seen[kart_id])
	return {}

func host_end() -> void:
	if over:
		return
	_order = _compute_order()
	for id: int in _order:
		_finish_tally(id)
	super.host_end()

## s the rivals still get once every player is done.
func _players_grace() -> float:
	return RULES.humans_done_grace

func _humans_done() -> bool:
	var any := false
	for id: int in _states:
		if session.owners.get(id, MatchSession.BOT_OWNER) != MatchSession.BOT_OWNER:
			any = true
			if not bool(_states[id]["finished"]):
				return false
	return any

func awards() -> Dictionary:
	var out := super.awards()
	out.erase("Most Smashes")
	_award(out, "Top Speed", "top_speed", "%s (%.0f km/h)")
	_award(out, "Drift King", "drift_m", "%s (%.0f m)")
	_award(out, "Closest Calls", "near_misses", "%s (%.0f)")
	_award(out, "Wrecking Ball", "wrecks", "%s (%.0f)")
	return out

func _award(out: Dictionary, title: String, key: String, text: String) -> void:
	var best := -1
	var most := 0.0
	for id: int in _order:
		var v := float(result_for(id).get(key, 0.0))
		if v > most:
			most = v
			best = id
	if best != -1:
		out[title] = text % [str(session.names.get(best, "?")), most]

# ------------------------------------------------------------------ every peer

func apply_event(kind: String, a: Array) -> void:
	super.apply_event(kind, a)
	match kind:
		"car_launch":
			_launch(int(a[0]), float(a[1]))
		"race_rocket":
			_launch(int(a[0]), def.race_rocket_speed)
			var car := session.karts.get(int(a[0])) as RedlineCar
			if car != null:
				car.add_nitro(RULES.perfect_nitro, GAIN_START)
		"race_finish":
			if session.is_host:
				_finish_tally(int(a[0]))
				if _humans_done():
					_grace_left = _players_grace() if _grace_left < 0.0 else minf(_grace_left, _players_grace())
		"race_result":
			results[int(a[0])] = a[1]
		"race_go":
			if civilians != null:
				civilians.time = 0.0
				if session.is_host:
					session.emit_event("civ_clock", [session.tick])
		"civ_clock":
			_go_tick = int(a[0])
		"civ_hit":
			if civilians != null:
				civilians.knock(int(a[1]), RedlineCivilians.unpack(a.slice(1)))
		"civ_back":
			if civilians != null:
				civilians.back(int(a[0]))
		"car_stunt":  # our own car (and the host's cars) did it already
			var flyer := session.karts.get(int(a[0])) as RedlineCar
			if flyer != null and flyer.remote and not flyer.predicted:
				flyer.show_stunt(int(a[1]), int(a[2]), int(a[3]), float(a[4]))
		"car_nitro":
			var burner := session.karts.get(int(a[0])) as RedlineCar
			if burner != null:
				burner.agree_level(int(a[1]))
		"car_wreck":
			var hit := session.karts.get(int(a[0])) as RedlineCar
			if hit != null:
				hit.wreck(int(a[2]))
		"car_ghost":
			var id := int(a[0])
			if bool(a[1]):
				ghosts[id] = 0.0
			else:
				ghosts.erase(id)
			if session.karts.has(id):
				(session.karts[id] as RedlineCar).set_ghost(bool(a[1]))
		"car_reset":
			resets[int(a[0])] = int(resets.get(int(a[0]), 0)) + 1
			_launch(int(a[0]), RULES.reset_speed)
		"wrong_way":
			if bool(a[1]):
				wrong_way[int(a[0])] = true
			else:
				wrong_way.erase(int(a[0]))
