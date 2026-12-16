class_name RacePanel
extends Control
## Race HUD (0.12.0): place (P2/8) beside the timer, lap and lap time under it, a big centred
## countdown / GO! / finishing place, and a WRONG WAY warning worked out on this device from the
## kart's velocity against the track direction. Presentation only.

const WRONG_WAY_SPEED := 3.0  ## m/s backwards along the track
const WRONG_WAY_DELAY := 1.0  ## s before the warning shows
const GO_SHOW := 1.2  ## s the GO! stays up

var session: MatchSession
var place_label: Label
var lap_label: Label
var countdown_label: Label
var wrong_way_label: Label
var _go_left: float = 0.0
var _was_go: bool = false
var _wrong_for: float = 0.0
var _hint: int = -1
var timing := RaceTiming.new()  ## 1.0.14: gaps and splits on this screen

static func ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: suffix = "st"
			2: suffix = "nd"
			3: suffix = "rd"
	return "%d%s" % [n, suffix]

## Personal best lap on a circuit, saved on this device (0.12.8). 0 = none yet.
static func best_lap(track_id: String) -> float:
	return float((Prefs.get_value("profile", "best_laps") as Dictionary).get(track_id, 0.0))

static func _save_best(track_id: String, t: float, lap_splits: PackedFloat32Array = PackedFloat32Array()) -> void:
	var all: Dictionary = (Prefs.get_value("profile", "best_laps") as Dictionary).duplicate()
	all[track_id] = t
	Prefs.set_value("profile", "best_laps", all)
	var sp: Dictionary = (Prefs.get_value("profile", "best_splits") as Dictionary).duplicate()
	sp[track_id] = lap_splits
	Prefs.set_value("profile", "best_splits", sp)

## Lap time at each timing point of the best lap on a circuit (1.0.14); empty before one is set.
static func best_splits(track_id: String) -> PackedFloat32Array:
	var v: Variant = (Prefs.get_value("profile", "best_splits") as Dictionary).get(track_id, PackedFloat32Array())
	return PackedFloat32Array(v) if v is PackedFloat32Array or v is Array else PackedFloat32Array()

const TOWER_ROWS := 4
const TOWER_NAME := 12  ## characters of a name in the standings

## Standings lines (1.0.14): the top four, or the leader and the cars around you when you're further back,
## each other car with its gap to you in seconds (- ahead of you, + behind).
static func tower(order: Array, names: Dictionary, me: int, gaps: Dictionary) -> PackedStringArray:
	var idx := order.find(me)
	var rows: Array[int] = []
	if idx < TOWER_ROWS:
		for i in mini(TOWER_ROWS, order.size()):
			rows.append(i)
	else:
		rows = [0, idx - 1, idx]
		if idx + 1 < order.size():
			rows.append(idx + 1)
	var lines := PackedStringArray()
	for i in rows:
		var id: int = order[i]
		var line := "%d. %s" % [i + 1, str(names.get(id, "?")).left(TOWER_NAME)]
		if id != me and gaps.has(id):
			line += "  %+.1f" % float(gaps[id])
		lines.append(line)
	return lines

## The standings as this screen shows them.
func tower_lines() -> PackedStringArray:
	var race := session.mode as RaceMode
	var me := session.local_kart_id
	var gaps := {}
	for id: int in race.positions():
		var g := timing.gap(id, me)
		if id != me and not is_nan(g):
			gaps[id] = g
	return tower(race.positions(), session.names, me, gaps)

func setup(p_session: MatchSession) -> void:
	session = p_session
	session.event_applied.connect(_on_event)
	name = "RacePanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	place_label = _make("HudTimer", "Place")
	lap_label = _make("HudLabel", "Lap")
	countdown_label = _make("PopupLabel", "Countdown")
	countdown_label.size = Vector2(800, 90)
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wrong_way_label = _make("HudStatus", "WrongWay")
	wrong_way_label.size = Vector2(600, 50)
	wrong_way_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _make(variation: String, node_name: String) -> Label:
	var l := Label.new()
	l.name = node_name
	l.theme_type_variation = variation
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

## `shift`: how far right the HUD's left column moved to clear a touch button (1.0.5).
func layout(safe: Rect2, shift: float = 0.0) -> void:
	var o := safe.position
	var cx := safe.position.x + safe.size.x * 0.5
	place_label.position = o + Vector2(230 + shift, 12)
	lap_label.position = o + Vector2(230 + shift, 56)
	countdown_label.position = Vector2(cx - countdown_label.size.x * 0.5, o.y + safe.size.y * 0.3)
	wrong_way_label.position = Vector2(cx - wrong_way_label.size.x * 0.5, o.y + safe.size.y * 0.5 - 40)

func _process(delta: float) -> void:
	var race := session.mode as RaceMode if session != null else null
	if race == null:
		return
	var me := session.local_kart_id
	if race.go and not race.over and race.track() != null:
		timing.update(race.track().path, session.karts, delta)
	var st := race.state(me)
	var total := race.positions().size()
	place_label.text = "P%d/%d" % [race.place_of(me), total] if race.place_of(me) > 0 else ""
	if st.is_empty():
		lap_label.text = ""
	else:
		var lap := clampi(int(st["laps"]) + 1, 1, race.laps_total())
		var lap_t := race.race_time - float(st["lap_start"]) if bool(st["started"]) and race.go else 0.0
		lap_label.text = "LAP %d/%d  %s" % [lap, race.laps_total(), _clock(lap_t)]
		var delta_best := timing.lap_delta(me, best_splits(_track_id()))
		if not is_nan(delta_best) and bool(st["started"]):
			lap_label.text += "  %+.2f" % delta_best  # up (-) or down (+) on your best lap here
		var best := best_lap(_track_id())
		if best > 0.0:
			lap_label.text += "   BEST %s" % _clock(best)
		if race.draft_target(me) != -1:
			lap_label.text += "   SLIPSTREAM"
	# Countdown, GO!, finish.
	if not st.is_empty() and bool(st["finished"]):
		countdown_label.text = "FINISHED %s" % ordinal(race.finish_order.find(me) + 1)
	elif not race.go:
		countdown_label.text = str(maxi(1, int(ceil(race.countdown_left)))) if race._last_count < 0 else str(race._last_count)
	elif not _was_go:
		_was_go = true
		_go_left = GO_SHOW
		countdown_label.text = "GO!"
	elif _go_left > 0.0:
		_go_left -= delta
		if _go_left <= 0.0:
			countdown_label.text = ""
	_update_wrong_way(race, me, delta)

func _update_wrong_way(race: RaceMode, me: int, delta: float) -> void:
	var t := race.track()
	var k: Kart = session.karts.get(me)
	if t == null or k == null or not race.go or k.disabled:
		_wrong_for = 0.0
		wrong_way_label.text = ROCKET_HINT if not race.go and k != null else ""  # 1.0.21
		return
	_hint = t.path.closest(k.get_kart_position(), _hint)
	var along := k.get_velocity().dot(t.path.dirs[_hint])
	_wrong_for = _wrong_for + delta if along < -WRONG_WAY_SPEED else 0.0
	wrong_way_label.text = "WRONG WAY" if _wrong_for >= WRONG_WAY_DELAY else ""

const ROCKET_HINT := "HOLD THE GAS ON 1: ROCKET START"

static func _clock(t: float) -> String:
	return "%d:%04.1f" % [int(t) / 60, fmod(t, 60.0)]

func _track_id() -> String:
	var race := session.mode as RaceMode
	return str(race.track().track_def.id) if race != null and race.track() != null else ""

const CALLOUT_AFTER := 5.0  ## s after GO before overtakes are called (the start is all shuffling)
var _last_order: Array = []  ## 1.0.24: the order before the latest race_pos
var _fastest: float = 0.0  ## the race's fastest lap so far (0 = none yet)

func _hud() -> Hud:
	return get_parent().get_parent() as Hud if get_parent() != null else null

## 1.0.24: the feed calls your own overtakes ("You passed X" / "X passed you") and every new fastest
## lap after the first one set.
func _callouts(kind: String, a: Array) -> void:
	var hud := _hud()
	if hud == null:
		return
	var me := session.local_kart_id
	if kind == "race_pos":
		var was := _last_order.find(me)
		var now := a.find(me)
		var race := session.mode as RaceMode
		var settled := race == null or not race.go or race.race_time >= CALLOUT_AFTER  # the start is a scrum
		if was >= 0 and now >= 0 and settled:
			for id: int in a:
				if id == me or not _last_order.has(id):
					continue
				var before_ahead := _last_order.find(id) < was
				var now_ahead := a.find(id) < now
				if before_ahead and not now_ahead:
					hud.feed("You passed %s" % session.names.get(id, "?"))
				elif not before_ahead and now_ahead:
					hud.feed("%s passed you" % session.names.get(id, "?"))
		_last_order = a.duplicate()
	elif kind == "race_lap":
		var t := float(a[2])
		if t <= 0.0:
			return
		if _fastest > 0.0 and t < _fastest:
			hud.feed("FASTEST LAP %s %s" % [session.names.get(int(a[0]), "?"), _clock(t)])
		if _fastest <= 0.0 or t < _fastest:
			_fastest = t

## A lap of mine finished: a new personal best is saved and called out. My start (1.0.21) too.
func _on_event(kind: String, a: Array) -> void:
	_callouts(kind, a)
	if (kind == "race_rocket" or kind == "race_wheelspin") and int(a[0]) == session.local_kart_id:
		var hud0 := get_parent().get_parent() as Hud if get_parent() != null else null
		if hud0 != null:
			hud0.show_popup("ROCKET START!" if kind == "race_rocket" else "WHEELSPIN!")
		Audio.play_ui("boost" if kind == "race_rocket" else "ui_error")
		return
	if kind != "race_lap" or int(a[0]) != session.local_kart_id:
		return
	var t := float(a[2])
	var id := _track_id()
	var best := best_lap(id)
	if id.is_empty() or t <= 0.0 or (best > 0.0 and t >= best):
		return
	_save_best(id, t, timing.finished_lap_splits(session.local_kart_id))
	PlayerStats.add("records")
	var hud := get_parent().get_parent() as Hud if get_parent() != null else null
	if hud != null:
		hud.show_popup("NEW LAP RECORD %s" % _clock(t))
