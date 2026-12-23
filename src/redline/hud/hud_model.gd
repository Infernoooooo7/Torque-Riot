class_name RedlineHudModel
extends RefCounted
## REDLINE's HUD as numbers: read once a frame from the match, drawn by RedlineHud, checked by tests.

const WRONG_WAY_SPEED := 4.0  ## m/s backwards along the track
const WRONG_WAY_DELAY := 0.8  ## s
const LAP_FLASH := 4.0  ## s the finished lap's time and delta stay up

var place: int = 0
var total: int = 0
var lap: int = 1
var laps: int = 1
var race_time: float = 0.0
var lap_time: float = 0.0
var last_lap: float = 0.0
var best_lap: float = 0.0  ## this device's best on the circuit; 0 = none
var delta_time: float = NAN  ## s up (-) or down (+) on it; NAN = unknown
var lap_flash: float = 0.0  ## s left of showing the lap just finished
var last_delta: float = NAN  ## the finished lap against the best before it
var ahead: int = -1  ## kart ids
var behind: int = -1
var gap_ahead: float = NAN  ## s
var gap_behind: float = NAN
var go: bool = false
var count: int = 0  ## the lights: 3, 2, 1 (0 = none showing)
var started: bool = false
var finished: bool = false
var wrong_way: bool = false
var respawn_in: float = -1.0
var drafting: bool = false
var kmh: int = 0
var gear: int = 1
var rpm: float = 0.0
var nitro: float = 0.0
var nitro_mark: Vector2 = Vector2.ZERO  ## the stretch of the tank where the second tap is a surge
var nitro_active: bool = false
var tap_again: int = 0  ## what a second tap on nitro would be right now: SURGE, BLAST, or 0
var drive := RedlineDriveState.new()
var timing := RaceTiming.new()
var _car: Kart
var _hint: int = -1
var _wrong_for: float = 0.0
var _splits := PackedFloat32Array()  ## of the best lap
var _track_id: String = ""

func setup(session: MatchSession) -> void:
	var race := session.mode as RaceMode
	if race != null and race.track() != null:
		_track_id = str(race.track().track_def.id)
	_load_best()

func _load_best() -> void:
	best_lap = RacePanel.best_lap(_track_id)
	_splits = RacePanel.best_splits(_track_id)

func update(session: MatchSession, delta: float) -> void:
	var race := session.mode as RaceMode
	var me := session.local_kart_id
	if race == null:
		return
	go = race.go
	race_time = race.race_time
	laps = race.laps_total()
	if go and not race.over and race.track() != null:
		timing.update(race.track().path, session.karts, delta)
	total = race.positions().size()
	place = race.place_of(me)
	var st := race.state(me)
	started = not st.is_empty() and bool(st["started"])
	finished = not st.is_empty() and bool(st["finished"])
	if finished and race.finish_place(me) > 0:
		place = race.finish_place(me)
	lap = clampi(int(st["laps"]) + 1, 1, laps) if not st.is_empty() else 1
	lap_time = race_time - float(st["lap_start"]) if started and go else 0.0
	delta_time = timing.lap_delta(me, _splits) if started else NAN
	lap_flash = maxf(0.0, lap_flash - delta)
	count = 0
	if not go:
		var n: int = race._last_count if race._last_count > 0 else int(ceil(race.countdown_left))
		count = n if n <= 3 else 0
	_neighbours(race, me)
	var k: Kart = session.karts.get(me)
	var rc := k as RedlineCar
	drafting = rc != null and go and rc.drafting
	_respawn(session, k, me)
	_read_car(k, delta)
	_wrong(race, k, delta)

func _neighbours(race: RaceMode, me: int) -> void:
	var order := race.positions()
	var i := order.find(me)
	ahead = order[i - 1] if i > 0 else -1
	behind = order[i + 1] if i >= 0 and i + 1 < order.size() else -1
	gap_ahead = absf(timing.gap(me, ahead)) if ahead != -1 else NAN
	gap_behind = absf(timing.gap(behind, me)) if behind != -1 else NAN

func _respawn(session: MatchSession, k: Kart, me: int) -> void:
	respawn_in = -1.0
	var h := session.combat.hull(me) if me != -1 and session.combat != null else null
	if h != null and h.smashed:
		respawn_in = h.respawn_left
	elif k != null and k.disabled:
		respawn_in = 0.0

func _read_car(k: Kart, delta: float) -> void:
	if k == null:
		return
	if k != _car:
		_car = k
		drive = RedlineDriveState.new()
		drive.setup(k)
	drive.update(delta)
	kmh = roundi(drive.kmh)
	gear = drive.gear
	rpm = drive.rpm
	nitro = drive.nitro
	var rc := k as RedlineCar
	tap_again = rc.second_tap() if rc != null else 0
	nitro_mark = rc.nitro_mark() if rc != null else Vector2.ZERO
	nitro_active = drive.nitro_active

func _wrong(race: RaceMode, k: Kart, delta: float) -> void:
	if k == null or not go or finished or k.disabled or race.track() == null:
		_wrong_for = 0.0
		wrong_way = false
		return
	var path := race.track().path
	_hint = RedlineDriveState.sample_at(path, k.get_kart_position(), _hint)
	var along := k.get_velocity().dot(path.dirs[_hint])
	_wrong_for = _wrong_for + delta if along < -WRONG_WAY_SPEED else 0.0
	wrong_way = _wrong_for >= WRONG_WAY_DELAY

## My lap is done: returns true when it's this device's best (and saves it).
func finish_lap(t: float, me: int) -> bool:
	if t <= 0.0:
		return false
	last_lap = t
	last_delta = t - best_lap if best_lap > 0.0 else NAN
	lap_flash = LAP_FLASH
	if _track_id.is_empty() or (best_lap > 0.0 and t >= best_lap):
		return false
	RacePanel._save_best(_track_id, t, timing.finished_lap_splits(me))
	_load_best()
	return true

static func clock(t: float) -> String:
	var ms := int(maxf(t, 0.0) * 100.0 + 0.0001)
	return "%d:%02d.%02d" % [ms / 6000, (ms / 100) % 60, ms % 100]

static func gear_text(g: int) -> String:
	return "R" if g < 0 else ("N" if g == 0 else str(g))
