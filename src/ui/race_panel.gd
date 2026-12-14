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

static func ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: suffix = "st"
			2: suffix = "nd"
			3: suffix = "rd"
	return "%d%s" % [n, suffix]

func setup(p_session: MatchSession) -> void:
	session = p_session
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

func layout(safe: Rect2) -> void:
	var o := safe.position
	var cx := safe.position.x + safe.size.x * 0.5
	place_label.position = o + Vector2(230, 12)
	lap_label.position = o + Vector2(230, 56)
	countdown_label.position = Vector2(cx - countdown_label.size.x * 0.5, o.y + safe.size.y * 0.3)
	wrong_way_label.position = Vector2(cx - wrong_way_label.size.x * 0.5, o.y + safe.size.y * 0.5 - 40)

func _process(delta: float) -> void:
	var race := session.mode as RaceMode if session != null else null
	if race == null:
		return
	var me := session.local_kart_id
	var st := race.state(me)
	var total := race.positions().size()
	place_label.text = "P%d/%d" % [race.place_of(me), total] if race.place_of(me) > 0 else ""
	if st.is_empty():
		lap_label.text = ""
	else:
		var lap := clampi(int(st["laps"]) + 1, 1, race.laps_total())
		var lap_t := race.race_time - float(st["lap_start"]) if bool(st["started"]) and race.go else 0.0
		lap_label.text = "LAP %d/%d  %s" % [lap, race.laps_total(), _clock(lap_t)]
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
		wrong_way_label.text = ""
		return
	_hint = t.path.closest(k.get_kart_position(), _hint)
	var along := k.get_velocity().dot(t.path.dirs[_hint])
	_wrong_for = _wrong_for + delta if along < -WRONG_WAY_SPEED else 0.0
	wrong_way_label.text = "WRONG WAY" if _wrong_for >= WRONG_WAY_DELAY else ""

static func _clock(t: float) -> String:
	return "%d:%04.1f" % [int(t) / 60, fmod(t, 60.0)]
