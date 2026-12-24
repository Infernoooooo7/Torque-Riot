class_name RedlineFreeRide
extends RedlineArcadeMode
## Free Ride (2.2): every world in one endless drive. Nothing to win and nobody to beat: whatever you do
## well (slides, jumps, tricks, near misses, tows, speed traps) goes into one chain that multiplies, and
## is yours, and paid, when you drive on cleanly. Rings of light lead into the next world, which is built
## while you drive. Offline: one player, in the one place this mode runs.
## Events: "free_chain" [id, points, times], "free_trap" [id, m/s, stars], "free_portal" [id, track].

signal travel(settings: Dictionary)  ## into the next world, with these settings

const ID := "free_ride"
const TELL_S := 0.1
const BUILD_AFTER_S := 2.5  ## s in a new world before the next one is started
const PAST_M := 25.0  ## m behind you before a ring leads elsewhere
const ENDLESS_S := 1.0e7
const SPEED_MAX := 90.0  ## m/s carried through a portal

var portals: RedlinePortals
var next_world: String = ""
var seen: Array = []  ## track ids of this trip
var best_chain: int = 0  ## of this visit
var travelling: bool = false
var _chains: Dictionary = {}  ## kart_id -> [points, times]
var _skills: int = 0
var _pause: float = 0.0  ## s since the last skill
var _slide_m: float = 0.0
var _untold: float = 0.0
var _build_in: float = BUILD_AFTER_S
var _at: float = NAN  ## m from the start line last tick
var _ideal: PackedFloat32Array = []

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	super.setup(p_session, p_def, p_lives)
	countdown_left = 0.0
	time_left = ENDLESS_S
	def.race_laps = int(ENDLESS_S)
	session.settings["redline_intro"] = false
	var here := str(track().track_def.id)
	seen = (session.settings.get("free_seen", []) as Array).duplicate()
	if not seen.has(here):
		seen.append(here)
	var t := track() as RedlineTrack
	if t != null and t.is_3d():
		RedlineRamps.build(t, true)
		portals = RedlinePortals.new()
		portals.setup(t, gates, rules.portal_color)
		t.add_child(portals)
		_choose_next()
	tree_exiting.connect(func() -> void:
		RedlineProfile.save().save_file()
		if not travelling:
			RedlineWorldAhead.drop())

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:  # the phone may never come back to us
		RedlineProfile.save().save_file()

func add_kart(kart_id: int) -> void:
	super.add_kart(kart_id)
	if not _is_player(kart_id):
		return
	points[kart_id] = float(session.settings.get("free_points", 0.0))
	_chains[kart_id] = [0.0, 1]
	var car := session.karts[kart_id] as RedlineCar
	car.near_miss.connect(func(_o: RedlineCar) -> void: host_skill(kart_id, rules.near_points))
	car.stunt_landed.connect(func(kind: int, turns: int) -> void:
		host_skill(kart_id, (rules.roll_points if kind == RedlineCar.STUNT_ROLL else rules.spin_points) * turns * (turns + 1) * 0.5))
	car.wall_hit.connect(func(speed: float) -> void:
		if speed >= rules.loses_at:
			_drop(kart_id))

func _is_player(id: int) -> bool:
	return session.owners.get(id, MatchSession.BOT_OWNER) != MatchSession.BOT_OWNER

# ------------------------------------------------------------------ for the display

func solo() -> bool:
	return true

func status(_id: int) -> String:
	return "WORLD %d OF %d" % [seen.size(), RedlineCareer.playable_tracks().size()]

func races() -> bool:
	return false

func clock_text(id: int) -> String:
	var c := chain_of(id)
	if float(c[0]) >= 1.0:
		return "%s  x%d" % [RedlineRewards.money(roundi(c[0])), c[1]]
	return _distance() if to_portal() >= 0.0 else " "

func _distance() -> String:
	return "%d m" % (roundi(to_portal() / 10.0) * 10)

## Where the next ring leads.
func note(id: int) -> Array:
	if to_portal() < 0.0:
		return ["", 0]
	var there := Redline.track(next_world).display_name.to_upper()
	return ["%s  %s" % [there, _distance()] if float(chain_of(id)[0]) >= 1.0 else "TO " + there, 1]

func gain_text(gained: float) -> String:
	return "BANKED  %s   +%s CR" % [RedlineRewards.money(roundi(gained)), RedlineRewards.money(roundi(gained * rules.credits_per_point))]

static func stars_text(n: int) -> String:
	return ["TOO SLOW", "GOOD", "GREAT", "PERFECT"][clampi(n, 0, 3)]

## [points so far, times] of the chain being driven.
func chain_of(id: int) -> Array:
	return _chains.get(id, [0.0, 1])

## m to the next ring; -1 = none.
func to_portal() -> float:
	if portals == null or is_nan(_at):
		return -1.0
	var out := INF
	for p in portals.spots:
		out = minf(out, fposmod(float(p["s"]) - _at, track().path.length))
	return out

# ------------------------------------------------------------------ host

## Everybody is on the move already.
func _judge_starts() -> void:
	for id: int in session.karts:
		session.emit_event("car_launch", [id, float(session.settings.get("free_speed", rules.roll_in)) if _is_player(id) else rules.roll_in])
	_press_left.clear()

## Something done well: into the chain, and one more on the multiplier.
func host_skill(id: int, gained: float) -> void:
	if not go or over or travelling:
		return
	_skills += 1
	_add(id, gained, true)

func _add(id: int, gained: float, tell: bool) -> void:
	_pause = 0.0
	var now: Array = [float(chain_of(id)[0]) + gained, clampi(_skills, 1, rules.mult_max)]
	if tell or _untold >= TELL_S:
		_untold = 0.0
		session.emit_event("free_chain", [id, now[0], now[1]])
	else:
		_chains[id] = now

func host_track(delta: float) -> void:
	super.host_track(delta)
	if not go or over or travelling or traffic == null:
		return
	var k := traffic.slot(session.local_kart_id)
	if k < 0:
		return
	var id := traffic.ids[k]
	_untold += delta
	_pause += delta
	_flow(id, traffic.cars[k], delta)
	if _pause >= rules.chain_s and float(chain_of(id)[0]) > 0.0:
		_bank(id)
	_watch_portals(id, k)
	if _build_in > 0.0 and not next_world.is_empty():
		_build_in -= delta
		if _build_in <= 0.0:
			RedlineWorldAhead.build(next_world, str(session.settings.get(RedlineTime.KEY, RedlineTime.OWN)))

## What pays by the metre and by the second.
func _flow(id: int, car: RedlineCar, delta: float) -> void:
	var v := car.get_velocity().length()
	if car.is_drifting() and car.grounded:
		var m := v * delta
		if _slide_m == 0.0 or _slide_m + m >= rules.drift_skill_m:
			_skills += 1
			_slide_m = 0.0
		_slide_m += m
		_add(id, m * rules.points_per_m * (1.0 + absf(car.slip) / rules.slip_full), false)
	else:
		_slide_m = 0.0
	if car.air_time >= RULES.air_min:
		_add(id, rules.air_points * delta, false)
	if car.drafting:
		_add(id, rules.draft_points * delta, false)
	if v >= rules.speed_from and float(chain_of(id)[0]) > 0.0:
		var since := _pause
		_add(id, rules.speed_points * delta, false)
		_pause = since  # speed alone keeps nothing alive

func _bank(id: int) -> void:
	var c := chain_of(id)
	var total := roundf(float(c[0]) * int(c[1]))
	_drop(id)
	if total >= 1.0:
		_give(id, total)

func _drop(id: int) -> void:
	_skills = 0
	_slide_m = 0.0
	if float(chain_of(id)[0]) > 0.0:
		session.emit_event("free_chain", [id, 0.0, 1])

func host_reset(id: int, reason: String) -> void:
	if _is_player(id):
		_drop(id)
		_at = NAN
	super.host_reset(id, reason)

func host_gate(id: int, gate: int, speed: float) -> void:
	if not _is_player(id):
		return
	if _ideal.is_empty():
		_ideal = traffic.line.speeds(session.karts[id] as RedlineCar, 1.0)
	var could := minf(_ideal[track().path.index_at(gates[gate])], (session.karts[id] as RedlineCar).stats.top_speed)
	var stars := rules.trap_stars.filter(func(share: float) -> bool: return speed >= could * share).size()
	session.emit_event("free_trap", [id, speed, stars])
	if stars > 0:
		host_skill(id, rules.trap_points * stars)

# ------------------------------------------------------------------ the rings

func _watch_portals(id: int, k: int) -> void:
	if portals == null:
		return
	var was := _at
	_at = traffic.s[k]
	if is_nan(was):
		return
	var step := _along(was, _at)
	if step <= 0.0 or step > def.race_gate_window:
		return
	for p in portals.spots:
		var to := _along(was, float(p["s"]))
		if to > 0.0 and to <= step and absf(traffic.lat[k] - float(p["lane"])) < RedlinePortals.RADIUS:
			_go_through(id, traffic.speed[k])
			return
		if to + PAST_M > 0.0 and to + PAST_M <= step:
			_choose_next()

func _go_through(id: int, speed: float) -> void:
	host_skill(id, rules.world_points)
	_bank(id)
	travelling = true
	session.emit_event("free_portal", [id, next_world])
	travel.emit(settings_for(next_world, id, speed))

func settings_for(world: String, id: int, speed: float) -> Dictionary:
	var out := session.settings.duplicate(true)
	out.erase("free_from")
	out["track"] = world
	out["seed"] = randi()
	out["free_points"] = points_of(id)
	out["free_speed"] = clampf(speed, rules.roll_in, SPEED_MAX)
	var been := seen.duplicate()
	if been.size() >= RedlineCareer.playable_tracks().size():
		been = [seen.back()]  # seen them all: round again
	if not been.has(world):
		been.append(world)
	out["free_seen"] = been
	return out

## A world this trip hasn't been to, else any other; never the one it just offered.
func _choose_next() -> void:
	var here := str(track().track_def.id)
	var others: Array[String] = []
	for t in RedlineCareer.playable_tracks():
		if str(t.id) != here and str(t.id) != next_world:
			others.append(str(t.id))
	var fresh := others.filter(func(w: String) -> bool: return not seen.has(w))
	if not fresh.is_empty():
		others.assign(fresh)
	if others.is_empty():
		return
	next_world = others.pick_random()
	portals.lead_to(Redline.track(next_world))
	_build_in = BUILD_AFTER_S

func apply_event(kind: String, a: Array) -> void:
	super.apply_event(kind, a)
	if kind == "free_chain":
		_chains[int(a[0])] = [float(a[1]), int(a[2])]
	elif kind == "arcade_points" and int(a[0]) == session.local_kart_id:
		best_chain = maxi(best_chain, roundi(float(a[2])))
		RedlineProfile.tip(roundi(float(a[2]) * rules.credits_per_point), RedlineArcade.best_key(ID, str(track().track_def.id)), roundi(float(a[2])))
