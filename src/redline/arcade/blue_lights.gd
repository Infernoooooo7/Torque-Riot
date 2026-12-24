class_name RedlineBlueLights
extends RedlineArcadeMode
## Blue Lights (2.6): every bot is a patrol car and the players are who they are after. The heat rises
## with the time and brings more of them; one that is left behind is sent again, further up the road
## when it's hot. Slow with one beside you, or wrecked, fills the meter: full is caught. Points for every
## metre, near miss and wrecked patrol car, times the heat, and a lot for still being free at the end.
## Events: "arcade_heat" [heat], "arcade_bust" [id, 0..1], "unit_off" [id] (taken off the road).

const NO_MEDAL_PLACE := 4
const TELL_S := 0.25  ## the metres and the meter go out this often
const FAR := 9999.0
const IDLE := 3.0  ## m/s: a patrol car this slow and out of reach is waiting for nothing

var heat: int = 1
var _units: Dictionary = {}  ## kart_id -> its number, 0..
var _busted: Dictionary = {}  ## kart_id -> true
var _danger: Dictionary = {}  ## kart_id -> 0..1
var _metres: Dictionary = {}  ## host: kart_id -> m not paid out yet
var _lost: Dictionary = {}  ## host: unit -> s out of reach
var _top: float = 0.0  ## host: m/s a patrol car starts from
var _tell_in: float = 0.0
var _send_in: float = 0.0
var _sent: int = 0

## Who turns up: [{"rival", "name", "look"}, ...] as MatchSession wants them.
static func patrol(d: RedlineArcadeDef, count: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in count:
		out.append({"rival": i % RedlineRivals.roster().count(), "name": "Unit %d" % (i + 1),
			"look": RedlineCars.sanitize_look({"car": d.police_cars[i % d.police_cars.size()], "paint": d.police_paint.to_html(false)})})
	return out

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	super.setup(p_session, p_def, p_lives)
	wreck_ease = rules.wreck_ease

func add_kart(kart_id: int) -> void:
	super.add_kart(kart_id)
	var car := session.karts[kart_id] as RedlineCar
	if session.owners.get(kart_id, MatchSession.BOT_OWNER) != MatchSession.BOT_OWNER:
		_danger[kart_id] = 0.0
		_metres[kart_id] = 0.0
		_top = maxf(_top, car.stats.top_speed)
		if session.is_host:
			car.near_miss.connect(func(_o: RedlineCar) -> void: _score(kart_id, rules.near_points))
		return
	var n := _units.size()
	_units[kart_id] = n
	(car.visual as RedlineCarVisual).set_police(true)
	if session.is_host:
		_equip(car)
	if n >= rules.units_at[0]:
		car.set_disabled(true)

func remove_kart(kart_id: int) -> void:
	for d: Dictionary in [_units, _danger, _metres, _lost, _busted]:
		d.erase(kart_id)
	super.remove_kart(kart_id)

## A patrol car is as good as what it has to catch, whatever that is.
func _equip(car: RedlineCar) -> void:
	for id: int in session.karts:
		var them := (session.karts[id] as RedlineCar).stats
		if not _units.has(id) and them.top_speed >= _top:
			for p: StringName in [&"accel_0_100", &"grip", &"brake_g", &"nitro_capacity", &"nitro_speed"]:
				car.stats.set(p, them.get(p))
	car.stats.top_speed = _top * _level_top()

func _level_top() -> float:
	return rules.unit_top[RedlineDriver.DRIVING.level(str(session.settings.get("bot_difficulty", "normal")))]

# ------------------------------------------------------------------ who is who

func is_unit(id: int) -> bool:
	return _units.has(id)

func units() -> Array:
	return _units.keys()

func runners() -> Array:
	return _states.keys().filter(func(id: int) -> bool: return not _units.has(id))

func is_busted(id: int) -> bool:
	return _busted.has(id)

func running(id: int) -> bool:
	return not _units.has(id) and _states.has(id) and not bool(_states[id]["finished"])

func danger(id: int) -> float:
	return float(_danger.get(id, 0.0))

## m to the nearest patrol car on the road.
func nearest_unit(id: int) -> float:
	var out := FAR
	if not session.karts.has(id):
		return out
	var at := (session.karts[id] as Kart).get_kart_position()
	for u: int in _units:
		var k := session.karts.get(u) as Kart
		if k != null and not k.disabled:
			out = minf(out, k.get_kart_position().distance_to(at))
	return out

# ------------------------------------------------------------------ for the display

func solo() -> bool:
	return runners().size() < 2

func status(_id: int) -> String:
	return "HEAT %d" % heat

func note(id: int) -> Array:
	if danger(id) > 0.0:
		return ["KEEP MOVING", -1]
	return ["" if solo() else rules.points_text(points_of(id)), 0]

func near_text(id: int) -> Array:
	var d := nearest_unit(id)
	var out := units().filter(func(u: int) -> bool: return session.karts.has(u) and not (session.karts[u] as Kart).disabled).size()
	return ["NEAREST  %d m" % roundi(d) if d < FAR else "NOBODY NEAR", "%d PATROL CARS" % out]

func finish_text(id: int) -> String:
	return "BUSTED" if _busted.has(id) else "YOU GOT AWAY"

func input_locked(kart_id: int) -> bool:
	return super.input_locked(kart_id) or _busted.has(kart_id) or _units.has(kart_id) and race_time < rules.head_start_s

func autopilot(kart_id: int) -> bool:
	return super.autopilot(kart_id) and not _busted.has(kart_id)

# ------------------------------------------------------------------ host

func host_tick(delta: float) -> void:
	super.host_tick(delta)
	if not go or over:
		return
	if is_nan(deadline):
		session.emit_event("arcade_clock", [race_time - delta + rules.time_s])
	var now := mini(rules.units_at.size(), 1 + int(race_time / rules.heat_every_s))
	if now > heat:
		session.emit_event("arcade_heat", [now])
	if race_time >= deadline and runners().any(running):
		for id: int in runners().filter(running):
			_give(id, rules.escape_points)
		host_stop_all()

func host_track(delta: float) -> void:
	super.host_track(delta)
	if not go or over or traffic == null:
		return
	_tell_in -= delta
	var tell := _tell_in <= 0.0
	if tell:
		_tell_in = TELL_S
	for id: int in runners():
		if running(id):
			_watch(id, delta, tell)
	_send_in -= delta
	for u: int in _units:
		_command(u, delta)

func _score(id: int, amount: float) -> void:
	if go and not over and running(id):
		_give(id, amount * heat)

## One player: metres, and how close they are to being caught.
func _watch(id: int, delta: float, tell: bool) -> void:
	var k := traffic.slot(id)
	_metres[id] += maxf(0.0, traffic.speed[k]) * delta * heat * rules.points_per_m
	var car := traffic.cars[k]
	var was := danger(id)
	var held := race_time >= rules.bust_from_s and car.get_velocity().length() < rules.bust_speed and nearest_unit(id) < rules.bust_near and not car.is_wrecked()
	_danger[id] = clampf(was + (delta / rules.bust_s if held else -delta / rules.bust_drain_s), 0.0, 1.0)
	if _danger[id] >= 1.0:
		_bust(id)
	elif tell:
		if was > 0.0:
			session.emit_event("arcade_bust", [id, _danger[id]])
		if _metres[id] >= 1.0:
			_pay_metres(id)

func _pay_metres(id: int) -> void:
	var m := float(_metres[id])
	_metres[id] = 0.0
	session.emit_event("arcade_points", [id, points_of(id) + m, 0.0, -1])

func _bust(id: int) -> void:
	_pay_metres(id)
	session.emit_event("arcade_bust", [id, 1.0])
	session.emit_event("race_finish", [id, _rank(id), race_time])

func host_wreck(wrecker: int, victim: int) -> void:
	if _units.has(victim):
		_score(wrecker, rules.wreck_points)

## One patrol car: its tank, its legs, and being sent again when it has lost them.
func _command(u: int, delta: float) -> void:
	var k := traffic.slot(u)
	var car := traffic.cars[k]
	var prey := _nearest_runner(k)
	if prey < 0:
		return
	var gap := traffic.ahead(k, prey)
	if not car.disabled:
		if not car.nitro_active:
			car.nitro = minf(1.0, car.nitro + rules.unit_tank_per_s * delta)
		car.stats.top_speed = _top * (_level_top() + rules.unit_edge * clampf(gap / rules.unit_edge_m, 0.0, 1.0))
		var idle := traffic.speed[k] < IDLE and car.get_kart_position().distance_to(traffic.cars[prey].get_kart_position()) > rules.bust_near
		var lost := idle or gap > rules.lost_m or gap < -rules.send_ahead_m - rules.lost_m
		_lost[u] = float(_lost.get(u, 0.0)) + delta if lost else 0.0
		if float(_lost[u]) < rules.lost_s:
			return
	if _send_in > 0.0 or int(_units[u]) >= rules.units_at[heat - 1]:
		return
	_send_in = rules.send_every_s
	_lost[u] = 0.0
	_sent += 1
	var ahead := heat >= rules.ahead_from_heat and _sent % 2 == 0
	_set_down(u, k, traffic.s[prey] + (rules.send_ahead_m if ahead else -rules.send_behind_m))
	session.emit_event("car_launch", [u, maxf(RULES.reset_speed, traffic.speed[prey] * (0.5 if ahead else 1.0))])

## The traffic slot of the player nearest along the road, -1 = nobody is running.
func _nearest_runner(k: int) -> int:
	var best := -1
	var near := INF
	for o in traffic.ids.size():
		if running(traffic.ids[o]) and not traffic.cars[o].disabled and absf(traffic.ahead(k, o)) < near:
			near = absf(traffic.ahead(k, o))
			best = o
	return best

func _look_after(id: int, k: int, t: Tally, delta: float) -> void:
	if not traffic.cars[k].disabled and not _busted.has(id):
		super._look_after(id, k, t, delta)

# ------------------------------------------------------------------ order and results

func _compute_order() -> Array:
	var ids := super._compute_order()
	return ids.filter(func(id: int) -> bool: return not _units.has(id)) + ids.filter(func(id: int) -> bool: return _units.has(id))

## Alone, medals take first, second and third place's money; together, places do.
func _result(id: int, t: Tally) -> Dictionary:
	var r := super._result(id, t)
	r["busted"] = _busted.has(id)
	if solo() and not _units.has(id):
		var got := rules.medal(roundi(points_of(id)))
		r["place"] = NO_MEDAL_PLACE - got
		r["place_label"] = RedlineArcade.MEDALS[got]
	return r

func race_rows() -> Array:
	return super.race_rows().slice(0, runners().size())

func apply_event(kind: String, a: Array) -> void:
	if kind == "arcade_bust":  # before race_finish, which works out the result
		_danger[int(a[0])] = float(a[1])
		if float(a[1]) >= 1.0:
			_busted[int(a[0])] = true
	elif kind == "arcade_heat":
		heat = int(a[0])
	elif kind == "unit_off" and session.karts.has(int(a[0])):
		(session.karts[int(a[0])] as Kart).set_disabled(true)
	elif kind == "car_wreck" and session.is_host and running(int(a[0])):
		_danger[int(a[0])] = minf(0.95, danger(int(a[0])) + rules.bust_wreck)
	super.apply_event(kind, a)
