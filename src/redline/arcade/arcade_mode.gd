class_name RedlineArcadeMode
extends RedlineMode
## What REDLINE's arcade games share: points, gates over the road, an order that isn't the road's, and an
## ending of their own. Host-authoritative like the race; clients follow the same events, plus:
## "arcade_points" [id, total, gained, gate or -1], "arcade_clock" [race time it runs out].

const ENDLESS := 99  ## laps, when the clock ends the game

var rules: RedlineArcadeDef
var points: Dictionary = {}  ## kart_id -> float
var gates: PackedFloat32Array = []  ## m from the start line
var deadline: float = NAN  ## race time the clock runs out; NAN = no clock
var _was: Dictionary = {}  ## host: kart_id -> m from the start line last tick
var _passed: Dictionary = {}  ## host: kart_id -> gates passed, in order

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	super.setup(p_session, p_def, p_lives)
	rules = RedlineArcade.of(session.settings)
	def.race_laps = rules.laps if rules.laps > 0 else ENDLESS
	var t := track() as RedlineTrack
	if t != null:
		gates = RedlineArcadeGates.places(t, rules)
		if not gates.is_empty():
			t.add_child(RedlineArcadeGates.make(t, rules, gates))

func add_kart(kart_id: int) -> void:
	super.add_kart(kart_id)
	points[kart_id] = 0.0
	_passed[kart_id] = 0

func remove_kart(kart_id: int) -> void:
	points.erase(kart_id)
	_passed.erase(kart_id)
	_was.erase(kart_id)
	super.remove_kart(kart_id)

# ------------------------------------------------------------------ for the display, on every peer

func points_of(id: int) -> float:
	return float(points.get(id, 0.0))

## s left on the clock that matters; NAN = the lap clock does.
func clock_left() -> float:
	return NAN if is_nan(deadline) else maxf(0.0, deadline - race_time)

## Beside the place: how the game stands.
func status(_id: int) -> String:
	return rules.title.to_upper()

## Under the clock: [text, good or bad, or nothing].
func note(_id: int) -> Array:
	return ["", 0]

## In the clock's place; "" = the clock itself.
func clock_text(_id: int) -> String:
	return ""

## What the big line says when these points come in.
func gain_text(gained: float) -> String:
	return "+%s" % rules.points_text(gained).to_upper()

## Beside a rival's name; "" = the gap in seconds.
func rival_note(id: int) -> String:
	return rules.points_text(points_of(id))

## Top right in place of the cars around you, [upper line, lower line]; empty = the cars around you.
func near_text(_id: int) -> Array:
	return []

## 0..1 of the way to losing it all: the red bar under the clock.
func danger(_id: int) -> float:
	return 0.0

func finish_text(_id: int) -> String:
	return "TIME'S UP"

## Alone, where the place would stand.
func place_text(id: int) -> String:
	return RedlineRewards.money(roundi(points_of(id)))

## Whether places are the order on the road (then passing somebody is worth a callout).
func by_road() -> bool:
	return false

## False where there is no start, no order and nobody to chase.
func races() -> bool:
	return true

func solo() -> bool:
	return rules.rivals_max == 0

func finish_place(id: int) -> int:
	return int((results.get(id, {}) as Dictionary).get("place", 0))

# ------------------------------------------------------------------ host

func host_track(delta: float) -> void:
	super.host_track(delta)
	if not go or over or gates.is_empty() or traffic == null:
		return
	for k in traffic.ids.size():
		var id := traffic.ids[k]
		if not _states.has(id) or bool(_states[id]["finished"]):
			continue
		var g := _gate_passed(id, traffic.s[k])
		if g >= 0:
			_passed[id] = int(_passed[id]) + 1
			host_gate(id, g, traffic.speed[k])

## The gate this car drove through since the last tick, or -1. Only the next one in order counts, so
## backing up and crossing again gains nothing.
func _gate_passed(id: int, s: float) -> int:
	var was := float(_was.get(id, s))
	_was[id] = s
	var step := _along(was, s)
	if step <= 0.0 or step > def.race_gate_window:
		return -1
	var g := int(_passed[id]) % gates.size()
	var to := _along(was, gates[g])
	return g if to > 0.0 and to <= step else -1

## m forward from a to b, -half a lap..half a lap.
func _along(a: float, b: float) -> float:
	var l := track().path.length
	return fposmod(b - a + l * 0.5, l) - l * 0.5

func host_gate(_id: int, _gate: int, _speed: float) -> void:
	pass

func _give(id: int, gained: float, gate: int = -1) -> void:
	session.emit_event("arcade_points", [id, points_of(id) + gained, gained, gate])

## Everybody still driving is done, in the order they stand.
func host_stop_all() -> void:
	for id: int in _compute_order():
		if not bool(_states[id]["finished"]):
			session.emit_event("race_finish", [id, _rank(id), race_time])
	_grace_left = rules.end_s

func _place_at_flag(id: int) -> int:
	return _rank(id)

func _rank(id: int) -> int:
	return _compute_order().find(id) + 1

## What the order goes by.
func standing_points(id: int) -> float:
	return points_of(id)

func _compute_order() -> Array:
	var ids: Array = _states.keys()
	ids.sort_custom(func(a: int, b: int) -> bool:
		var pa := standing_points(a)
		var pb := standing_points(b)
		if not is_equal_approx(pa, pb):
			return pa > pb
		var ra := progress(a)
		var rb := progress(b)
		return ra > rb or (ra == rb and a < b))
	return ids

func _players_grace() -> float:
	return rules.end_s

func _result(id: int, t: Tally) -> Dictionary:
	var r := super._result(id, t)
	r["place"] = _rank(id)
	r["arcade"] = rules.id
	r["points"] = points_of(id)
	return r

## Places can still change after a car has crossed the line: everybody's numbers go out again.
func host_end() -> void:
	if over:
		return
	for t: Tally in _seen.values():
		t.done = false
	super.host_end()

func race_rows() -> Array:
	var rows: Array = []
	for i in _order.size():
		var id: int = _order[i]
		rows.append([i + 1, str(session.names.get(id, "?")), rules.points_text(points_of(id)), "—", int(scores.get(id, 0))])
	return rows

func apply_event(kind: String, a: Array) -> void:
	super.apply_event(kind, a)
	match kind:
		"arcade_points":
			points[int(a[0])] = float(a[1])
		"arcade_clock":
			deadline = float(a[0])
