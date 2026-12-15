class_name BaseMode
extends Node
## Scoring rules for a mode (SPEC §6). Host decides and emits "score"/"round"/"round_end" events;
## every peer applies them in apply_event so standings and the timer agree everywhere.

signal score_changed(kart_id: int, score: int)
signal round_clock(time_left: float)
signal round_ended(standings: Array, awards: Dictionary)
signal crown_changed(kart_id: int)

var def: ModeDef
var session: MatchSession
var scores: Dictionary = {}  ## kart_id -> int
var time_left: float = 0.0
var over: bool = false
var revenge: Dictionary = {}  ## kart_id -> revenge smashes
var crown: int = -1  ## Bounty Crown holder (-1: none / tie)
var crown_breaks: Dictionary = {}  ## kart_id -> smashes of the crown holder
var lives: Dictionary = {}  ## kart_id -> lives left (only when lives_limit > 0)
var lives_limit: int = 0
var _clock_accum: float = 0.0

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	session = p_session
	def = p_def
	time_left = def.round_time
	lives_limit = p_lives
	if not def.crates:  # mode without Scrap Crates (the lobby's own settings stay untouched)
		session.settings = session.settings.duplicate()
		session.settings["weapons"] = []

func add_kart(kart_id: int) -> void:
	scores[kart_id] = 0
	revenge[kart_id] = 0
	crown_breaks[kart_id] = 0
	if lives_limit > 0:
		lives[kart_id] = lives_limit

func remove_kart(kart_id: int) -> void:
	scores.erase(kart_id)
	lives.erase(kart_id)
	if session.is_host:
		host_update_crown()

# ------------------------------------------------------------------ hooks for modes
## Can `attacker` damage `victim`? (Crew Brawl: no friendly fire.)
func allows_damage(_attacker: int, _victim: int) -> bool:
	return true

## Inputs held (race countdown): the kart gets an empty InputFrame this tick.
func input_locked(_kart_id: int) -> bool:
	return false

## Weapons held (race start): Fire does nothing this tick.
func fire_locked(_kart_id: int) -> bool:
	return false

## Host: where a smashed kart comes back, [pos, heading]; empty = the arena's spawn points (Race:
## its last checkpoint).
func respawn_pose(_kart_id: int) -> Array:
	return []

## Host, every tick before the mode's own tick (Race reads kart positions here).
func host_track(_delta: float) -> void:
	pass

## Handling speed multiplier a mode imposes on a kart (Beacon Hold holder).
func speed_mult_for(_kart_id: int) -> float:
	return 1.0

## Does a smashed kart come back? (lives)
func can_respawn(kart_id: int) -> bool:
	return lives_limit <= 0 or int(lives.get(kart_id, 1)) > 0

## Does the crown pay a bonus in this mode?
func crown_pays() -> bool:
	return true

## Host: a smash happened (victim, attacker or -1).
func host_on_smash(victim: int, attacker: int, victim_last_smasher_of_attacker: bool) -> void:
	if over:
		return
	if lives_limit > 0 and lives.has(victim):
		session.emit_event("lives", [victim, maxi(0, int(lives[victim]) - 1)])
	if attacker >= 0 and attacker != victim and scores.has(attacker):
		var broke_crown := victim == crown
		var pts := points_for_smash(victim, attacker)
		session.emit_event("score", [attacker, int(scores[attacker]) + pts, 1 if victim_last_smasher_of_attacker else 0,
			1 if broke_crown else 0])
		host_update_crown()
		if def.score_limit > 0 and int(scores[attacker]) >= def.score_limit:
			host_end()
			return
	if lives_limit > 0:
		host_check_last_standing()

## Host: a hit landed (Beacon Hold drops the beacon).
func host_on_hit(_victim: int) -> void:
	pass

## Host: Wreck Echo steal — the killer loses a point, the ghost gains one.
func host_on_ghost_steal(ghost: int, killer: int) -> void:
	if over or not scores.has(ghost) or not scores.has(killer) or int(scores[killer]) <= 0:
		return  # nothing to steal
	session.emit_event("score", [killer, int(scores[killer]) - 1, 0, 0])
	session.emit_event("score", [ghost, int(scores[ghost]) + 1, 0, 0])
	host_update_crown()

## Host: the crown goes to the unique leader with points; ties (or nobody scoring) = no crown.
func host_update_crown() -> void:
	var best := -1
	var best_score := 0
	var tie := false
	for id: int in scores:
		var sc := int(scores[id])
		if sc > best_score:
			best_score = sc
			best = id
			tie = false
		elif sc == best_score and sc > 0:
			tie = true
	var holder := -1 if tie else best
	if holder != crown:
		session.emit_event("crown", [holder])

## Host (lives on): end the round when one kart is left alive.
func host_check_last_standing() -> void:
	var alive := 0
	for id: int in lives:
		if int(lives[id]) > 0:
			alive += 1
	if alive <= 1:
		host_end()

## Smashing the Bounty Crown holder pays crown_bonus (SPEC §5.2).
func points_for_smash(victim: int, _attacker: int) -> int:
	return def.crown_bonus if (victim == crown and crown_pays()) else def.smash_points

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

## [[kart_id, name, score], ...] best first; ties broken by kart id for determinism. With lives on,
## karts still in the game rank above eliminated ones (last kart standing wins).
func standings() -> Array:
	var rows: Array = []
	for id: int in scores:
		rows.append([id, str(session.names.get(id, "?")), int(scores[id])])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		var aa := _alive_rank(a[0])
		var ab := _alive_rank(b[0])
		if aa != ab:
			return aa > ab
		return a[2] > b[2] or (a[2] == b[2] and a[0] < b[0]))
	return rows

## Lives mode: 1 if still in the game, else 0. Without lives everyone counts as alive.
func _alive_rank(kart_id: int) -> int:
	if lives_limit <= 0:
		return 1
	return 1 if int(lives.get(kart_id, 0)) > 0 else 0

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
	var cb := -1
	var cb_n := 0
	for id: int in crown_breaks:
		if int(crown_breaks[id]) > cb_n:
			cb_n = int(crown_breaks[id])
			cb = id
	if cb != -1:
		out["Crown Breaker"] = str(session.names.get(cb, "?"))
	return out

func winner_id() -> int:
	var rows := standings()
	return -1 if rows.is_empty() else int(rows[0][0])

## Host: whether a player's car drives itself now (1.0.22: the victory lap after a race finish).
func autopilot(_kart_id: int) -> bool:
	return false

## Host: a player's input while the mode holds the cars (1.0.21 race starts read it).
func observe_held_input(_kart_id: int, _frame: InputFrame) -> void:
	pass

## Clients, every tick (1.0.14): clocks that run between the host's events.
func client_tick(_delta: float) -> void:
	pass

func apply_event(kind: String, a: Array) -> void:
	match kind:
		"score":
			scores[int(a[0])] = int(a[1])
			if a.size() > 2 and int(a[2]) == 1:
				revenge[int(a[0])] = int(revenge.get(int(a[0]), 0)) + 1
			if a.size() > 3 and int(a[3]) == 1:
				crown_breaks[int(a[0])] = int(crown_breaks.get(int(a[0]), 0)) + 1
			score_changed.emit(int(a[0]), int(a[1]))
		"crown":
			crown = int(a[0])
			crown_changed.emit(crown)
		"lives":
			lives[int(a[0])] = int(a[1])
		"round":
			time_left = float(a[0])
			round_clock.emit(time_left)
		"round_end":
			over = true
			time_left = 0.0
			round_ended.emit(a[0], a[1])
