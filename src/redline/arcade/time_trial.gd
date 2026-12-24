class_name RedlineTimeTrial
extends RedlineArcadeMode
## Time Trial (2.10): three laps alone against the ghost of your best one, or a pace car until there is one. Points
## are hundredths of a second, fewest best; the medal times are worked out from what this car could do here.

const NO_MEDAL_PLACE := 4
const HUNDREDTHS := 100.0

var targets: PackedFloat32Array = []  ## s for bronze, silver, gold
var run: RedlineGhostRun

## The session names the car on this phone only after the mode has it, so this waits for the first tick.
func host_tick(delta: float) -> void:
	if run == null and session.karts.has(session.local_kart_id):
		_prepare(session.karts[session.local_kart_id] as RedlineCar)
	super.host_tick(delta)

func _prepare(car: RedlineCar) -> void:
	var line := RedlineRaceLine.of(track())
	var ideal := line.ideal_time(line.speeds(car, RedlineDriver.DRIVING.brake_use), car.stats.top_speed)
	targets.clear()
	for k in rules.medal_pace:
		targets.append(ideal * k)
	run = RedlineGhostRun.new()
	session.add_child(run)
	run.setup(self)

func remove_kart(kart_id: int) -> void:
	if run != null and kart_id == session.local_kart_id:
		run.queue_free()
		run = null
	super.remove_kart(kart_id)

## 0 none, 1 bronze, 2 silver, 3 gold.
func medal(lap_s: float) -> int:
	var n := 0
	for t in targets:
		n += 1 if lap_s > 0.0 and lap_s <= t else 0
	return n

func best(id: int) -> float:
	return points_of(id) / HUNDREDTHS

func status(id: int) -> String:
	return "LAP %d/%d" % [mini(int(state(id).get("laps", 0)) + 1, rules.laps), rules.laps]

func note(_id: int) -> Array:
	var gap := run.gap() if run != null else NAN
	if is_nan(gap):
		return ["", 0]
	return ["%+.1f" % gap, 1 if gap <= 0.0 else -1]

func place_text(id: int) -> String:
	return RedlineArcade.MEDALS[medal(best(id))].to_upper() if medal(best(id)) > 0 else ""

func near_text(id: int) -> Array:
	var got := medal(best(id))
	if targets.is_empty():
		return []
	var next := "%s  %s" % [RedlineArcade.MEDALS[got + 1].to_upper(), RedlineHudModel.clock(targets[got])] if got < targets.size() else "ALL MEDALS WON"
	return [next, "GHOST  %s" % RedlineHudModel.clock(run.ghost.time) if run != null and not run.ghost.pace else "PACE CAR"]

func finish_text(id: int) -> String:
	return "BEST LAP  %s" % RedlineHudModel.clock(best(id)) if best(id) > 0.0 else "FINISHED"

func _compute_order() -> Array:
	var ids: Array = _states.keys()
	ids.sort_custom(func(a: int, b: int) -> bool:
		var pa := points_of(a) if points_of(a) > 0.0 else INF
		var pb := points_of(b) if points_of(b) > 0.0 else INF
		return pa < pb or pa == pb and a < b)
	return ids

func _rank(id: int) -> int:
	return NO_MEDAL_PLACE - medal(best(id))

func _result(id: int, t: Tally) -> Dictionary:
	var r := super._result(id, t)
	r["place_label"] = RedlineArcade.MEDALS[medal(best(id))]
	return r

func apply_event(kind: String, a: Array) -> void:
	super.apply_event(kind, a)
	if kind == "race_lap":
		var id := int(a[0])
		var p := roundf(float(a[2]) * HUNDREDTHS)
		if points_of(id) <= 0.0 or p < points_of(id):
			points[id] = p
