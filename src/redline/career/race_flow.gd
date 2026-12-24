class_name RedlineRaceFlow
## Between a REDLINE race and the career: reads what the race did, pays for it exactly once, and says
## what comes next. Works offline and in a LAN match (every device pays its own player).

const RECEIPT := "redline_receipt"  ## the session's meta: paid, and what for
const WALLS := "redline_walls"  ## wall hits of the local car (missing = this build cannot tell)

static var _session: WeakRef = null  ## the race the rewards screen belongs to

## Call once per REDLINE match, after its setup.
static func attach(session: MatchSession) -> void:
	_session = weakref(session)
	var on_car := func(id: int) -> void:
		var car: Kart = session.karts.get(id)
		if id == session.local_kart_id and car != null and car.has_signal(&"wall_hit"):
			session.set_meta(WALLS, 0)
			car.connect(&"wall_hit", func(_speed: float) -> void: session.set_meta(WALLS, int(session.get_meta(WALLS)) + 1))
	session.kart_spawned.connect(on_car)
	on_car.call(session.local_kart_id)
	session.tree_exiting.connect(func() -> void:  # left before the rewards opened: still paid
		if session.mode != null and session.mode.over:
			pay(session))

static func current() -> MatchSession:
	return _session.get_ref() as MatchSession if _session != null else null

## What the local player did: RedlineMode.result_for() where it exists, over the race's own numbers.
static func result_of(session: MatchSession, extra: Dictionary = {}) -> Dictionary:
	var me := session.local_kart_id
	var race := session.mode as RaceMode
	var st := race.state(me)
	var out := {"place": race.place_of(me), "finished": bool(st.get("finished", false)), "time": float(st.get("finish_time", 0.0)),
		"best_lap": float(st.get("best_lap", 0.0)), "top_speed": 0.0, "drift_m": 0.0, "near_misses": 0, "air_s": 0.0, "nitro_uses": 0,
		"clean": session.has_meta(WALLS) and int(session.get_meta(WALLS)) == 0}
	var own: Variant = race.call(&"result_for", me) if race.has_method(&"result_for") else {}
	for more: Variant in [extra, own]:
		if more is Dictionary:
			for k: String in more:
				if more[k] != null:
					out[k] = more[k]
	var arcade := RedlineArcade.of(session.settings)
	out["track"] = str(race.track().track_def.id) if race.track() != null else ""
	out["event"] = str(session.settings.get("event", ""))
	out["daily"] = str(session.settings.get(RedlineDaily.KEY, ""))
	out["rating"] = RedlineField.rating_of((session.looks.get(me, {}) as Dictionary).get(RedlineCars.LOOK_KEY, {}))
	out["prize"] = int(session.settings["redline_prize"]) if session.settings.has("redline_prize") else RedlineRewards.quick_prize(
		_field_average(session), arcade.prize_laps if arcade != null else race.laps_total(), str(session.settings.get("bot_difficulty", "normal")))
	return out

## LAN: the prize follows how fast the other cars are.
static func _field_average(session: MatchSession) -> float:
	var sum := 0.0
	var n := 0
	for id: int in session.looks:
		if id != session.local_kart_id:
			sum += RedlineField.rating_of((session.looks[id] as Dictionary).get(RedlineCars.LOOK_KEY, {}))
			n += 1
	return sum / n if n > 0 else 0.0

## Pays for the finished race once; later calls return the same receipt.
static func pay(session: MatchSession, extra: Dictionary = {}) -> Dictionary:
	if session.has_meta(RECEIPT):
		return session.get_meta(RECEIPT)
	if not session.mode is RaceMode or session.local_kart_id == -1:
		return {}
	var receipt := RedlineProfile.award(result_of(session, extra))
	session.set_meta(RECEIPT, receipt)
	return receipt

## The same race again, with the car as it is now.
static func again(race: Dictionary) -> Dictionary:
	var e := RedlineCareer.event(str(race.get("event", "")))
	var look := RedlineProfile.player_look()
	if e != null:
		return RedlineCareer.event_race(e, look, randi())
	if race.has(RedlineDaily.KEY):
		return RedlineDaily.race(str(race[RedlineDaily.KEY]))
	if not race.has("redline_field"):
		return race.duplicate(true)
	var time := str(race.get(RedlineTime.KEY, RedlineTime.OWN))
	if race.has(RedlineArcade.KEY):
		return RedlineArcade.race(str(race[RedlineArcade.KEY]), str(race["track"]), int(race["bots"]), str(race["bot_difficulty"]), str(race["weather"]), look, randi(), time)
	return RedlineCareer.quick_race(str(race["track"]), int(race["race_laps"]), int(race["bots"]), str(race["bot_difficulty"]), str(race["weather"]), look, randi(),
		str(race.get(RedlineCivilians.KEY, "none")), time)
