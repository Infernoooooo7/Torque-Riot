class_name RaceMode
extends BaseMode
## Race (0.12.0): laps of a RaceTrack circuit with weapons on. Host-authoritative:
## - Countdown: inputs are held for `race_countdown` s ("race_count" 3, 2, 1, then "race_go").
## - Laps: the first forward crossing of the line starts lap 1. A lap counts only when every key gate
##   (evenly spaced round the loop) was crossed forward in order since the last crossing, so
##   reversing back and forth over the line gains nothing. "race_lap" [id, laps, lap_time].
## - Live order: by laps-of-net-line-crossings * length + distance along the lap; the host sends
##   "race_pos" [ids...] every `race_positions_every` s. Finishers rank by finishing order.
## - Smashed karts respawn after `respawn_time` at their last checkpoint (every `checkpoint_every` m),
##   facing down the track.
## - The race ends when everyone has finished, `race_finish_grace` s after the winner, or at the
##   time cap. Race points by place (`race_points`) are the round's score.

const DEFAULT_TRACK := "riot_ring"

var go: bool = false
var countdown_left: float = 0.0
var race_time: float = 0.0  ## s since GO
var _states: Dictionary = {}  ## kart_id -> {started, laps, base, gate, s, hint, lap_start, best_lap, finished, finish_time}
var _order: Array = []  ## live order, kart ids
var finish_order: Array = []  ## kart ids in finishing order
var smashes: Dictionary = {}  ## kart_id -> smashes dealt (awards)
var _last_count: int = -1
var _pos_accum: float = 0.0
var _grace_left: float = -1.0

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	super.setup(p_session, p_def, p_lives)
	countdown_left = def.race_countdown

func track() -> RaceTrack:
	return session.arena as RaceTrack

func add_kart(kart_id: int) -> void:
	super.add_kart(kart_id)
	smashes[kart_id] = 0
	_states[kart_id] = {"started": false, "laps": 0, "base": -1, "gate": 0, "s": 0.0, "hint": -1,
		"lap_start": 0.0, "best_lap": 0.0, "finished": false, "finish_time": 0.0}
	if not _order.has(kart_id):
		_order.append(kart_id)

func remove_kart(kart_id: int) -> void:
	_states.erase(kart_id)
	_order.erase(kart_id)
	finish_order.erase(kart_id)
	super.remove_kart(kart_id)

func state(kart_id: int) -> Dictionary:
	return _states.get(kart_id, {})

## Metres of race done (negative on the grid, behind the line).
func progress(kart_id: int) -> float:
	var st: Dictionary = _states.get(kart_id, {})
	if st.is_empty() or track() == null:
		return -INF
	return float(st["base"]) * track().path.length + float(st["s"])

func positions() -> Array:
	return _order

## 1-based live place, 0 if unknown.
func place_of(kart_id: int) -> int:
	return _order.find(kart_id) + 1

func laps_total() -> int:
	return def.race_laps

func input_locked(_kart_id: int) -> bool:
	return not go

func fire_locked(_kart_id: int) -> bool:
	return not go or race_time < def.race_weapons_after

func crown_pays() -> bool:
	return false

func points_for_smash(_victim: int, _attacker: int) -> int:
	return 0

func host_on_smash(victim: int, attacker: int, _revenge: bool) -> void:
	if attacker >= 0 and attacker != victim and smashes.has(attacker):
		smashes[attacker] = int(smashes[attacker]) + 1

func respawn_pose(kart_id: int) -> Array:
	var st: Dictionary = _states.get(kart_id, {})
	var t := track()
	if st.is_empty() or t == null:
		return []
	var every := t.track_def.checkpoint_every
	var cp := floorf(float(st["s"]) / every) * every
	var lane := (float(kart_id % 3) - 1.0) * def.race_respawn_lane  # side by side if several come back here
	var pos := t.path.pos_at(cp) + t.path.right_at(t.path.index_at(cp)) * lane
	return [pos, t.path.heading_at(cp)]

# ------------------------------------------------------------------ host

func host_tick(delta: float) -> void:
	if over:
		return
	if not go:
		countdown_left = maxf(0.0, countdown_left - delta)
		var n := int(ceil(countdown_left))
		if n != _last_count and n > 0:
			_last_count = n
			session.emit_event("race_count", [n])
		if countdown_left <= 0.0:
			session.emit_event("race_go", [])
		return
	race_time += delta
	super.host_tick(delta)  # time cap
	if over:
		return
	_pos_accum += delta
	if _pos_accum >= def.race_positions_every:
		_pos_accum = 0.0
		var order := _compute_order()
		if order != _order:
			session.emit_event("race_pos", order)
	if _grace_left >= 0.0:
		_grace_left -= delta
		if _grace_left <= 0.0:
			host_end()

func host_track(_delta: float) -> void:
	if not go or over or track() == null:
		return
	var path := track().path
	var L := path.length
	var gates := maxi(1, track().track_def.key_checkpoints)
	for id: int in _states:
		if not session.karts.has(id):
			continue
		var st: Dictionary = _states[id]
		var kart: Kart = session.karts[id]
		if kart.disabled:
			continue
		var first := int(st["hint"]) < 0
		var idx := path.closest(kart.get_kart_position(), int(st["hint"]))
		var prev_s := float(st["s"])
		var s := path.dist_of(idx)
		st["hint"] = idx
		st["s"] = s
		if first:
			continue  # first reading on the grid: nothing was crossed
		if prev_s > L - def.race_gate_window and s < def.race_gate_window:
			_crossed_line_forward(id, st, gates)
		elif prev_s < def.race_gate_window and s > L - def.race_gate_window:
			st["base"] = int(st["base"]) - 1  # backwards over the line
		elif bool(st["started"]) and int(st["gate"]) < gates - 1:
			var g_s := L * float(int(st["gate"]) + 1) / gates
			if prev_s < g_s and s >= g_s and s - prev_s < def.race_gate_window:
				st["gate"] = int(st["gate"]) + 1

func _crossed_line_forward(id: int, st: Dictionary, gates: int) -> void:
	st["base"] = int(st["base"]) + 1
	if bool(st["finished"]):
		return
	if not bool(st["started"]):
		st["started"] = true
		st["gate"] = 0
		st["lap_start"] = race_time
		return
	if int(st["gate"]) < gates - 1:
		return  # skipped part of the lap: no lap
	st["gate"] = 0
	var lap_time := race_time - float(st["lap_start"])
	st["lap_start"] = race_time
	session.emit_event("race_lap", [id, int(st["laps"]) + 1, lap_time])
	if int(st["laps"]) >= def.race_laps:
		session.emit_event("race_finish", [id, finish_order.size() + 1, race_time])
		if _grace_left < 0.0:
			_grace_left = def.race_finish_grace
		var all_done := true
		for k: int in _states:
			if not bool(_states[k]["finished"]):
				all_done = false
		if all_done:
			host_end()

func _compute_order() -> Array:
	var ids: Array = _states.keys()
	ids.sort_custom(func(a: int, b: int) -> bool:
		var fa := finish_order.find(a)
		var fb := finish_order.find(b)
		if fa != -1 or fb != -1:
			if fa == -1:
				return false
			if fb == -1:
				return true
			return fa < fb
		var pa := progress(a)
		var pb := progress(b)
		return pa > pb or (pa == pb and a < b))
	return ids

func host_end() -> void:
	if over:
		return
	var order := _compute_order()
	for i in order.size():
		var pts := def.race_points[i] if i < def.race_points.size() else 0
		session.emit_event("score", [order[i], pts, 0, 0])
	session.emit_event("race_pos", order)
	super.host_end()

## Race standings: finishing order, then the live order of the rest. [[id, name, points], ...]
func standings() -> Array:
	var rows: Array = []
	for id: int in _order:
		rows.append([id, str(session.names.get(id, "?")), int(scores.get(id, 0))])
	return rows

func awards() -> Dictionary:
	var out := {}
	var best := -1
	var best_t := INF
	for id: int in _states:
		var t := float(_states[id]["best_lap"])
		if t > 0.0 and t < best_t:
			best_t = t
			best = id
	if best != -1:
		out["Fastest Lap"] = "%s (%.2f s)" % [str(session.names.get(best, "?")), best_t]
	var top := -1
	var top_n := 0
	for id: int in smashes:
		if int(smashes[id]) > top_n:
			top_n = int(smashes[id])
			top = id
	if top != -1:
		out["Most Smashes"] = str(session.names.get(top, "?"))
	return out

# ------------------------------------------------------------------ every peer

func apply_event(kind: String, a: Array) -> void:
	match kind:
		"race_count":
			_last_count = int(a[0])
			if track() != null:
				track().set_start_lights(track().START_LIGHTS - int(a[0]) + 1 if int(a[0]) < 3 else 2, false)
		"race_go":
			go = true
			countdown_left = 0.0
			if track() != null:
				track().set_start_lights(0, true)
		"race_pos":
			_order = a.duplicate()
		"race_lap":
			var st: Dictionary = _states.get(int(a[0]), {})
			if not st.is_empty():
				st["laps"] = int(a[1])
				var t := float(a[2])
				if float(st["best_lap"]) <= 0.0 or t < float(st["best_lap"]):
					st["best_lap"] = t
		"race_finish":
			var st2: Dictionary = _states.get(int(a[0]), {})
			if not st2.is_empty():
				st2["finished"] = true
				st2["finish_time"] = float(a[2])
			if not finish_order.has(int(a[0])):
				finish_order.append(int(a[0]))
		_:
			super.apply_event(kind, a)
