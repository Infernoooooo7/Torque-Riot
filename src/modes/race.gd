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
## Race weather (1.0.6): "changing" = the random shifts (as before); the rest last the whole race.
const WEATHERS: Array[String] = ["changing", "clear", "storm", "fog"]
const WEATHER_NAMES: Array[String] = ["Changing", "Clear", "Storm", "Fog"]

static func weather_of(settings: Dictionary) -> String:
	var w := str(settings.get("weather", "changing"))
	return w if WEATHERS.has(w) else "changing"
const DEFAULT_CUP := "riot_cup"

## Practice: the settings of the next Cup race, carried across the scene reload (empty = fresh).
static var practice_next: Dictionary = {}

# ------------------------------------------------------------------ Cup (0.12.1)
## Cup points are kept by driver name in settings["cup_points"]; settings["cup_round"] is the race
## index. Single races (no "cup") are unaffected.
## Every Cup in data/cups, in menu order.
static func cups() -> Array[CupDef]:
	var out: Array[CupDef] = []
	for id in _ids("res://data/cups"):
		out.append(load("res://data/cups/%s.tres" % id) as CupDef)
	out.sort_custom(func(a: CupDef, b: CupDef) -> bool: return a.order < b.order)
	return out

## Every circuit in data/tracks, by name.
static func track_ids() -> PackedStringArray:
	return _ids("res://data/tracks")

## Not DirAccess: in the APK that finds `x.tres.remap`, so on a phone there were no cups at all, and Daily closed the
## game (until 2.18.1; tests/unit/test_packed_folders.gd).
static func _ids(folder: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for f in ResourceLoader.list_directory(folder):
		if f.ends_with(".tres"):
			out.append(f.get_basename())
	out.sort()
	return out

static func load_cup(settings: Dictionary) -> CupDef:
	var id := str(settings.get("cup", ""))
	if id.is_empty() or not ResourceLoader.exists("res://data/cups/%s.tres" % id):
		return null
	return load("res://data/cups/%s.tres" % id)

static func cup_round(settings: Dictionary) -> int:
	var cup := load_cup(settings)
	return 0 if cup == null else clampi(int(settings.get("cup_round", 0)), 0, cup.race_count() - 1)

static func is_last_cup_race(settings: Dictionary) -> bool:
	var cup := load_cup(settings)
	return cup != null and cup_round(settings) >= cup.race_count() - 1

## Totals after this race: [[name, points], ...] best first (ties by name).
static func cup_rows(settings: Dictionary, standings: Array) -> Array:
	var totals: Dictionary = (settings.get("cup_points", {}) as Dictionary).duplicate()
	for r: Array in standings:
		totals[str(r[1])] = int(totals.get(str(r[1]), 0)) + int(r[2])
	var rows: Array = []
	for n: String in totals:
		rows.append([n, int(totals[n])])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] or (a[1] == b[1] and str(a[0]) < str(b[0])))
	return rows

## Settings for the match after this one: the next Cup race with the points so far, or a fresh Cup
## after the last race. Anything else rematches unchanged.
static func after_race(settings: Dictionary, standings: Array) -> Dictionary:
	if load_cup(settings) == null:
		return settings
	var out := settings.duplicate(true)
	if is_last_cup_race(settings):
		out["cup_round"] = 0
		out["cup_points"] = {}
		return out
	var totals := {}
	for r: Array in cup_rows(settings, standings):
		totals[r[0]] = r[1]
	out["cup_round"] = cup_round(settings) + 1
	out["cup_points"] = totals
	return out

## "Riot Cup — race 2 of 4" (empty for a single race).
static func cup_title(settings: Dictionary) -> String:
	var cup := load_cup(settings)
	if cup == null:
		return ""
	return "%s — race %d of %d" % [cup.display_name, cup_round(settings) + 1, cup.race_count()]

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

func _place_at_flag(_kart_id: int) -> int:
	return finish_order.size() + 1

## The place a finished kart took, 0 while it still races.
func finish_place(kart_id: int) -> int:
	return finish_order.find(kart_id) + 1

func laps_total() -> int:
	return def.race_laps

# ------------------------------------------------------------------ slipstream (0.12.8)
var _draft: Dictionary = {}  ## kart_id -> seconds in a tow (host)

## The kart `kart_id` is tucked in behind, or -1 (pure geometry; the HUD calls it on any peer).
func draft_target(kart_id: int) -> int:
	if not session.karts.has(kart_id):
		return -1
	var me := session.karts[kart_id] as Kart
	if me.disabled or me.get_speed() < def.draft_min_speed:
		return -1
	var fwd := me.forward_dir()
	var pos := me.get_kart_position()
	for id: int in session.karts:
		if id == kart_id:
			continue
		var other := session.karts[id] as Kart
		if other.disabled or other.get_velocity().dot(fwd) < def.draft_min_speed:
			continue
		var d := other.get_kart_position() - pos
		d.y = 0.0
		var along := d.dot(fwd)
		if along < def.draft_min or along > def.draft_max:
			continue
		if (d - fwd * along).length() <= def.draft_lateral:
			return id
	return -1

func drafting(kart_id: int) -> bool:
	return float(_draft.get(kart_id, 0.0)) >= def.draft_build

func speed_mult_for(kart_id: int) -> float:
	return 1.0 + def.draft_bonus if drafting(kart_id) else 1.0

func input_locked(kart_id: int) -> bool:
	return not go or race_time < float(_spin_until.get(kart_id, -1.0))

## A too-early start still spinning its wheels (1.0.23 smoke reads it).
func spinning(kart_id: int) -> bool:
	return go and race_time < float(_spin_until.get(kart_id, -1.0))

## 1.0.22: a player who has finished cruises a victory lap on autopilot.
func autopilot(kart_id: int) -> bool:
	var st: Dictionary = _states.get(kart_id, {})
	return not st.is_empty() and bool(st["finished"]) and session.owners.get(kart_id, MatchSession.BOT_OWNER) != MatchSession.BOT_OWNER

# ------------------------------------------------------------------ 1.0.21: rocket starts

var _press_left: Dictionary = {}  ## kart_id -> countdown left when the gas went down (held since)
var _spin_until: Dictionary = {}  ## kart_id -> race time a wheelspin start ends
var rockets: Array = []  ## kart ids that launched this race (tests)

func observe_held_input(kart_id: int, frame: InputFrame) -> void:
	if go:
		return
	if frame.throttle > 0.5:
		if not _press_left.has(kart_id):
			_press_left[kart_id] = countdown_left
	else:
		_press_left.erase(kart_id)

## At GO: gas held since the last second of the countdown launches the car; held since earlier spins
## its wheels for a moment. Hard bots launch. Players who press at GO just pull away.
func _judge_starts() -> void:
	for id: int in session.karts:
		var owner_peer: int = session.owners.get(id, MatchSession.BOT_OWNER)
		if owner_peer == MatchSession.BOT_OWNER:
			if session.bot_rockets(id):
				session.emit_event("race_rocket", [id])
			continue
		if not _press_left.has(id):
			continue
		if float(_press_left[id]) <= def.race_rocket_window:
			session.emit_event("race_rocket", [id])
		else:
			session.emit_event("race_wheelspin", [id])
	_press_left.clear()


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
			_judge_starts()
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

## Clients run the race clock themselves from GO (the host sends events, not its clock), 1.0.14.
func client_tick(delta: float) -> void:
	if go and not over:
		race_time += delta

func host_track(delta: float) -> void:
	if not go or over or track() == null:
		return
	for id: int in session.karts:
		_draft[id] = float(_draft.get(id, 0.0)) + delta if draft_target(id) != -1 else 0.0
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
		session.emit_event("race_finish", [id, _place_at_flag(id), race_time])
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

## Results table (0.12.9): [[place, name, time / gap / "DNF", best lap, points], ...] in race order.
func race_rows() -> Array:
	var rows: Array = []
	var win_t := 0.0
	for i in _order.size():
		var id: int = _order[i]
		var st: Dictionary = _states.get(id, {})
		var time_s := "DNF"
		if not st.is_empty() and bool(st["finished"]):
			var t := float(st["finish_time"])
			if i == 0:
				win_t = t
				time_s = RacePanel._clock(t)
			else:
				time_s = "+%.1f s" % (t - win_t)
		var best := float(st.get("best_lap", 0.0)) if not st.is_empty() else 0.0
		rows.append([i + 1, str(session.names.get(id, "?")), time_s, RacePanel._clock(best) if best > 0.0 else "—",
			int(scores.get(id, 0))])
	return rows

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
			if not session.is_host:  # the lap timer runs from GO here; the host starts it at the line
				for st0: Dictionary in _states.values():
					st0["started"] = true
					st0["lap_start"] = race_time
			if track() != null:
				track().set_start_lights(0, true)
		"race_rocket":
			rockets.append(int(a[0]))
			var rk: Kart = session.karts.get(int(a[0]))
			if session.is_host and rk != null:
				rk.push(rk.forward_dir() * maxf(0.0, def.race_rocket_speed - rk.get_speed()))
		"race_wheelspin":
			_spin_until[int(a[0])] = race_time + def.race_wheelspin_s
		"race_pos":
			_order = a.duplicate()
		"race_lap":
			var st: Dictionary = _states.get(int(a[0]), {})
			if not st.is_empty():
				st["laps"] = int(a[1])
				var t := float(a[2])
				if not session.is_host:
					st["lap_start"] = race_time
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
