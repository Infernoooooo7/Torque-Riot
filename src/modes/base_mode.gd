class_name BaseMode
extends Node
## Scoring rules for a mode (SPEC §6). Host decides and emits "score"/"round"/"round_end" events;
## every peer applies them in apply_event so standings and the timer agree everywhere.

signal score_changed(kart_id: int, score: int)
signal round_clock(time_left: float)
signal round_ended(standings: Array, awards: Dictionary)

var def: ModeDef
var session: MatchSession
var scores: Dictionary = {}  ## kart_id -> int
var time_left: float = 0.0
var over: bool = false
var revenge: Dictionary = {}  ## kart_id -> revenge smashes
var _clock_accum: float = 0.0

func setup(p_session: MatchSession, p_def: ModeDef) -> void:
	session = p_session
	def = p_def
	time_left = def.round_time

func add_kart(kart_id: int) -> void:
	scores[kart_id] = 0
	revenge[kart_id] = 0

## Host: a smash happened (victim, attacker or -1).
func host_on_smash(victim: int, attacker: int, victim_last_smasher_of_attacker: bool) -> void:
	if over or attacker < 0 or attacker == victim or not scores.has(attacker):
		return
	var pts := points_for_smash(victim, attacker)
	session.emit_event("score", [attacker, int(scores[attacker]) + pts, 1 if victim_last_smasher_of_attacker else 0])
	if def.score_limit > 0 and int(scores[attacker]) >= def.score_limit:
		host_end()

## Override for bonuses (Bounty Crown in M4).
func points_for_smash(_victim: int, _attacker: int) -> int:
	return def.smash_points

func host_tick(delta: float) -> void:
	if over:
		return
	time_left = maxf(0.0, time_left - delta)
	_clock_accum += delta
	if _clock_accum >= 1.0 or time_left <= 0.0:
		_clock_accum = 0.0
		session.emit_event("round", [time_left])
	if time_left <= 0.0:
		host_end()

func host_end() -> void:
	if over:
		return
	session.emit_event("round_end", [standings(), awards()])

## [[kart_id, name, score], ...] best first; ties broken by kart id for determinism.
func standings() -> Array:
	var rows: Array = []
	for id: int in scores:
		rows.append([id, str(session.names.get(id, "?")), int(scores[id])])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2] or (a[2] == b[2] and a[0] < b[0]))
	return rows

func awards() -> Dictionary:
	var out := {}
	var rows := standings()
	if not rows.is_empty() and int(rows[0][2]) > 0:
		out["Most Smashes"] = rows[0][1]
	var best := -1
	var best_n := 0
	for id: int in revenge:
		if int(revenge[id]) > best_n:
			best_n = int(revenge[id])
			best = id
	if best != -1:
		out["Best Revenge"] = str(session.names.get(best, "?"))
	return out

func winner_id() -> int:
	var rows := standings()
	return -1 if rows.is_empty() else int(rows[0][0])

func apply_event(kind: String, a: Array) -> void:
	match kind:
		"score":
			scores[int(a[0])] = int(a[1])
			if a.size() > 2 and int(a[2]) == 1:
				revenge[int(a[0])] = int(revenge.get(int(a[0]), 0)) + 1
			score_changed.emit(int(a[0]), int(a[1]))
		"round":
			time_left = float(a[0])
			round_clock.emit(time_left)
		"round_end":
			over = true
			time_left = 0.0
			round_ended.emit(a[0], a[1])
