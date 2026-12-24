class_name RedlineHud
extends Hud
## REDLINE's race HUD: place and lap (top left) over the minimap, clock and best-lap delta (top centre),
## the cars around you (top right), speed / gear / revs beside the thumb buttons with the nitro tank
## wrapped round NITRO, and one stack of callouts. Keeps Hud's interface (setup, touch, results, pause,
## photo mode, its signals) but none of kart battle's hull, weapon or crosshair pieces. Numbers come from
## RedlineHudModel; nothing here touches the race except ending it early offline once you've finished.

signal card_closed(result: Dictionary)  ## the finish card was dismissed (rewards open after this)

const TUNING: RedlineShowTuning = preload("res://data/redline/show.tres")
## The career's rewards screen; it opens after the card when it exists, else the standard results.
const REWARDS_SCENE := "res://src/redline/ui/rewards.tscn"
const WAITING := "Waiting for the others to finish"
const ROCKET_TOUCH := "HOLD NITRO ON 1 FOR A PERFECT START"
const ROCKET_KEYS := "HOLD THE GAS ON 1 FOR A PERFECT START"
const GO_SHOW := 1.0  ## s
const POP := 1.08
const POP_S := 0.22
const PLACE_FLASH_S := 0.9
const FEED_S := 3.0
const NOTICE_S := 1.8
const FLASH_UP := Color(0.24, 0.95, 0.5)
const FLASH_DOWN := Color(1.0, 0.36, 0.26)
const COUNT_COLORS: Array[Color] = [Color(0.18, 1.0, 0.75), Color(1.0, 0.85, 0.3), Color(1.0, 0.54, 0.12), Color(1.0, 0.25, 0.15)]
const BAR_FILL := Color(0.18, 0.9, 1.0)
const FADE_RATE := 6.0
const RESET_KMH := 12  ## slower than this for RESET_AFTER s counts as stopped
const RESET_AFTER := 1.5
const RESET_TICKS := 45  ## how long a press holds the reset input (the rules ask for half a second)
const DANGER_SIZE := Vector2(240, 14)
const RESET_SIZE := Vector2(260, 64)

var model := RedlineHudModel.new()
var arcade: RedlineArcadeMode  ## null in an ordinary race
var watch: RedlineRaceWatch
var replay: RedlineReplay
var callout_view: RedlineCalloutView
var card: RedlineFinishCard
var place_label: Label
var total_label: Label
var lap_label: Label
var clock_label: Label
var delta_label: Label
var ahead_label: Label
var behind_label: Label
var speed_label: Label
var unit_label: Label
var gear_label: Label
var rev_gauge: ColorRect
var nitro_bar: HudBar
var danger_bar: HudBar  ## an arcade game's own danger (Blue Lights: nearly caught)
var notice: Label
var warn: Label
var hint: Label
var feed_label: Label
var count_label: Label
var reset_button: Button  ## "Back to road", touch only
var _slow_for: float = 0.0
var intro_hidden: bool = false  ## the fly-by is on: only the letterbox shows (RedlineIntro sets it)
var _root: Control
var _drive: Control  ## everything about driving: fades out at the finish and in the fly-by
var _last_place: int = 0
var _place_flash: float = 0.0
var _place_color := Color.WHITE
var _count_shown: int = -1
var _count_pop: float = 0.0
var _go_left: float = 0.0
var _was_go: bool = false
var _feed_left: float = 0.0
var _finish_wait: float = -1.0
var _round: Array = []  ## [standings, awards] once the round is over
var _card_done: bool = false

func setup(p_session: MatchSession, with_touch: bool) -> void:
	session = p_session
	layer = 10
	model.setup(session)
	arcade = session.mode as RedlineArcadeMode
	watch = RedlineRaceWatch.new()
	add_child(watch)
	watch.setup(session, TUNING)
	_root = _full(self, "Root")
	_drive = _full(_root, "Drive")
	place_label = _text("RacePlaceLabel", "Place")
	total_label = _text("RaceTotalLabel", "Total")
	lap_label = _text("RaceSmallLabel", "Lap")
	clock_label = _text("RaceTimeLabel", "Clock", HORIZONTAL_ALIGNMENT_CENTER)
	delta_label = _text("RaceGoodLabel", "Delta", HORIZONTAL_ALIGNMENT_CENTER)
	ahead_label = _text("RaceSmallLabel", "Ahead", HORIZONTAL_ALIGNMENT_RIGHT)
	behind_label = _text("RaceDimLabel", "Behind", HORIZONTAL_ALIGNMENT_RIGHT)
	minimap = RedlineMinimap.new()
	minimap.name = "Minimap"
	_drive.add_child(minimap)
	minimap.size = Vector2.ONE * RedlineHudLayout.MAP
	minimap.setup(session)
	rev_gauge = RedlineGauge.make(RedlineGauge.REV)
	rev_gauge.name = "Revs"
	_drive.add_child(rev_gauge)
	speed_label = _text("RaceSpeedLabel", "Speed", HORIZONTAL_ALIGNMENT_CENTER)
	unit_label = _text("RaceDimLabel", "Unit")
	unit_label.text = "km/h"
	gear_label = _text("RaceGearLabel", "Gear")
	nitro_bar = HudBar.new()
	nitro_bar.name = "Nitro"
	nitro_bar.fill = BAR_FILL
	nitro_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive.add_child(nitro_bar)
	danger_bar = HudBar.new()
	danger_bar.name = "Danger"
	danger_bar.fill = FLASH_DOWN
	danger_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	danger_bar.visible = false
	_drive.add_child(danger_bar)
	callout_view = RedlineCalloutView.new()
	_drive.add_child(callout_view)
	callout_view.setup(watch.callouts)
	notice = _text("RaceNoticeLabel", "Notice", HORIZONTAL_ALIGNMENT_CENTER, _root)
	popup = notice
	warn = _text("RaceWarnLabel", "Warning", HORIZONTAL_ALIGNMENT_CENTER)
	hint = _text("RaceSmallLabel", "Hint", HORIZONTAL_ALIGNMENT_CENTER)
	feed_label = _text("RaceSmallLabel", "Feed", HORIZONTAL_ALIGNMENT_CENTER, _root)
	count_label = _text("RaceBigLabel", "Count", HORIZONTAL_ALIGNMENT_CENTER, _root)
	pause_button = Button.new()
	pause_button.name = "PauseButton"
	pause_button.text = "II"
	pause_button.theme_type_variation = "SmallButton"
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.pressed.connect(open_pause)
	_root.add_child(pause_button)
	reset_button = Button.new()
	reset_button.name = "BackToRoad"
	reset_button.text = "Back to road"
	reset_button.theme_type_variation = "SmallButton"
	reset_button.focus_mode = Control.FOCUS_NONE
	reset_button.visible = false
	reset_button.pressed.connect(_on_reset_pressed)
	_root.add_child(reset_button)
	if with_touch:
		touch = RedlineTouch.new()
		_root.add_child(touch)
	session.event_applied.connect(_on_race_event)
	session.mode.round_ended.connect(_on_round_end)
	watch.passed.connect(func(id: int, _clean: bool) -> void: feed("You passed %s" % _kart_name(id)))
	GraphicsSettings.frame_cap_changed.connect(_on_frame_cap_changed)
	if GraphicsSettings.heat_limit() > 0:
		_on_frame_cap_changed(GraphicsSettings.effective_fps_cap(), GraphicsSettings.heat_limit())
	var stats := StatsTracker.new()
	add_child(stats)
	stats.setup(session, self)

func _full(parent: Node, n: String) -> Control:
	var c := Control.new()
	c.name = n
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c

func _text(variation: String, node_name: String, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, parent: Control = null) -> Label:
	var l := _label(parent if parent != null else _drive, Vector2.ZERO, variation, node_name)
	l.horizontal_alignment = align
	return l

# ---------------------------------------------------------------- Hud's interface

func show_popup(text: String, _variation: String = "") -> void:
	notice.text = text
	notice.visible = true
	popup_left = NOTICE_S

func feed(line: String) -> void:
	feed_label.text = line
	_feed_left = FEED_S

func kill_feed_lines() -> PackedStringArray:
	return PackedStringArray([feed_label.text]) if _feed_left > 0.0 else PackedStringArray()

const TIPS: PackedStringArray = [
	"STEER: The car accelerates by itself. Steer with the arrows on the left; slide your thumb from one to the other.",
	"NITRO: One tap lights it. Tap again when the ring reaches the white mark: PERFECT SURGE. Braking or drifting puts it out.",
	"REDLINE BLAST: With a full tank, tap NITRO twice quickly. Any car you touch is wrecked.",
	"360 SPIN: Tap DRIFT twice quickly. It knocks rivals away, and started just before a ramp it goes on in the air.",
	"RAMPS: Steer or press DRIFT in the air. A leaning ramp rolls the car by itself.",
	"DRIFT: Press it in a bend and keep steering. Drifting fills the nitro, the longer the faster.",
	"MORE NITRO: Near misses, jumps and driving close behind another car fill it too.",
	"BRAKE: Only for the tightest corners.",
	"PERFECT START: Hold NITRO when the last light comes on.",
]

func open_pause() -> void:
	super.open_pause()
	if pause_menu != null and is_instance_valid(pause_menu):
		pause_menu.set("how_tips", TIPS)

func open_how_to_play() -> void:
	if how_to != null and is_instance_valid(how_to):
		return
	var h: Screen = load(HOWTO_SCENE).instantiate()
	h.set("tips", TIPS)
	h.set("pauses", Net.state == Net.State.OFFLINE)
	how_to = h
	add_child.call_deferred(h)

## Photos show the car, not the streaks across the screen.
func open_photo_mode() -> void:
	super.open_photo_mode()
	if photo == null or session.redline_fx == null:
		return
	session.redline_fx.lens_effects(false)
	photo.exited.connect(func() -> void: session.redline_fx.lens_effects(true))

# ---------------------------------------------------------------- layout

func _layout() -> void:
	var safe := TouchControls.safe_rect(get_viewport().get_visible_rect().size)
	var on := touch != null and touch.visible
	var left_handed := on and bool(touch.custom.get("left_handed", false))
	var lay := RedlineHudLayout.compute(safe, touch.rects if on else {}, left_handed)
	var p: Rect2 = lay["place"]
	place_label.position = p.position
	total_label.position = p.position + Vector2(place_label.get_minimum_size().x + 6.0, p.size.y * 0.5)
	_put(lap_label, lay["lap"])
	minimap.position = (lay["map"] as Rect2).position
	var c: Rect2 = lay["clock"]
	_put(clock_label, Rect2(c.position, Vector2(c.size.x, 50)))
	_put(delta_label, Rect2(c.position + Vector2(0, 48), Vector2(c.size.x, 36)))
	_put(danger_bar, Rect2(c.position + Vector2((c.size.x - DANGER_SIZE.x) * 0.5, 84), DANGER_SIZE))
	var g: Rect2 = lay["gaps"]
	_put(ahead_label, Rect2(g.position, Vector2(g.size.x, 34)))
	_put(behind_label, Rect2(g.position + Vector2(0, 36), Vector2(g.size.x, 34)))
	var pb: Rect2 = lay["pause"]
	pause_button.position = pb.position
	pause_button.size = pb.size
	var s: Rect2 = lay["speed"]
	rev_gauge.position = s.position
	rev_gauge.size = Vector2(s.size.x, s.size.x)
	_put(speed_label, Rect2(s.position + Vector2(0, 34), Vector2(s.size.x, 100)))
	gear_label.position = s.position + Vector2(s.size.x * 0.28, 122)
	unit_label.position = s.position + Vector2(s.size.x * 0.47, 132)
	nitro_bar.visible = not on
	nitro_bar.position = s.position + Vector2(8, -RedlineHudLayout.BAR_H - 8)
	nitro_bar.size = Vector2(s.size.x - 16, RedlineHudLayout.BAR_H)
	var n: Rect2 = lay["notice"]
	_put(notice, n)
	var co: Rect2 = lay["callouts"]
	if popup_left > 0.0:
		co.position.y = n.end.y  # a notice pushes the callouts down a row
	_put(callout_view, co)
	var w: Rect2 = lay["warn"]
	_put(warn, w)
	_put(reset_button, Rect2(w.position + Vector2((w.size.x - RESET_SIZE.x) * 0.5, w.size.y + 12.0), RESET_SIZE))
	_put(hint, Rect2(w.position + Vector2(0, safe.size.y * 0.24), w.size))
	_put(feed_label, lay["feed"])
	_put(count_label, Rect2(Vector2(n.position.x, safe.position.y + safe.size.y * 0.2), Vector2(n.size.x, 230)))
	count_label.pivot_offset = count_label.size * 0.5
	place_label.pivot_offset = Vector2(40, 60)

static func _put(c: Control, r: Rect2) -> void:
	c.position = r.position
	if c.size != r.size:
		c.size = r.size

# ---------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	if session == null or session.mode == null:
		return
	model.update(session, delta)
	_layout()
	var real := delta / maxf(Engine.time_scale, 0.01)
	if touch != null:
		if (touch as RedlineTouch).copilot == null and session.karts.has(session.local_kart_id) and session.arena is RedlineTrack:
			(touch as RedlineTouch).copilot = RedlineCopilot.new(session, session.local_kart_id)
		(touch as RedlineTouch).racing = model.go and not model.finished
		touch.visible = not intro_hidden and not model.finished and card == null
	_drive.modulate.a = move_toward(_drive.modulate.a, 0.0 if intro_hidden or model.finished else 1.0, FADE_RATE * real)
	_drive.visible = _drive.modulate.a > 0.0
	pause_button.visible = not intro_hidden and card == null and results == null
	_show_place(delta)
	_show_times()
	_show_gaps()
	_show_speed()
	_show_messages(delta)
	_show_reset(delta)
	_show_count(delta)
	if _finish_wait >= 0.0:
		_finish_wait -= real
		if _finish_wait < 0.0:
			open_card()

static func _write(l: Label, t: String) -> void:
	if l.text != t:
		l.text = t

func _show_place(delta: float) -> void:
	if arcade != null and arcade.solo():  # nobody to beat: your points stand where the place would
		_write(place_label, arcade.place_text(session.local_kart_id))
		_write(total_label, "")
		return
	if model.place != _last_place:
		if _last_place > 0 and model.place > 0 and model.go:
			_place_flash = PLACE_FLASH_S
			_place_color = FLASH_UP if model.place < _last_place else FLASH_DOWN
		_last_place = model.place
		_write(place_label, str(model.place) if model.place > 0 else "")
		_write(total_label, "/%d" % model.total if model.place > 0 else "")
	_place_flash = maxf(0.0, _place_flash - delta)
	var f := _place_flash / PLACE_FLASH_S
	place_label.modulate = Color.WHITE.lerp(_place_color, f)
	place_label.scale = Vector2.ONE * (lerpf(1.0, POP, f) if not Prefs.reduced_motion() else 1.0)

func _show_times() -> void:
	if arcade != null:
		_show_arcade()
		return
	_write(lap_label, "LAP %d/%d" % [model.lap, model.laps])
	if model.lap_flash > 0.0:  # the lap just finished, to the hundredth
		_write(clock_label, RedlineHudModel.clock(model.last_lap))
		_show_delta(model.last_delta, "%+.2f")
		return
	_write(clock_label, _tenths(model.lap_time if model.started else 0.0))
	if is_nan(model.delta_time) or not model.go:
		_write(delta_label, "BEST %s" % RedlineHudModel.clock(model.best_lap) if model.best_lap > 0.0 else "")
		_variation(delta_label, "RaceDimLabel")
	else:
		_show_delta(model.delta_time, "%+.1f")

const LOW_CLOCK_S := 5.0
const NOTES: Array[StringName] = [&"RaceBadLabel", &"RaceDimLabel", &"RaceGoodLabel"]

## An arcade game says for itself how it stands; its clock, if it has one, takes the lap clock's place.
func _show_arcade() -> void:
	var me := session.local_kart_id
	_write(lap_label, arcade.status(me))
	var left := arcade.clock_left()
	danger_bar.visible = arcade.danger(me) > 0.0 and not model.finished
	danger_bar.value = arcade.danger(me)
	var n: Array = arcade.note(me)
	_write(delta_label, n[0] if model.go else "")
	_variation(delta_label, NOTES[int(n[1]) + 1])
	if not arcade.clock_text(me).is_empty():
		_write(clock_label, arcade.clock_text(me).strip_edges())
		return
	if is_nan(left):
		_write(clock_label, _tenths(model.lap_time if model.started else 0.0))
		return
	_write(clock_label, _tenths(left))
	clock_label.modulate = FLASH_DOWN if left < LOW_CLOCK_S else Color.WHITE

func _show_delta(d: float, format: String) -> void:
	_write(delta_label, format % d if not is_nan(d) else "")
	_variation(delta_label, "RaceGoodLabel" if d <= 0.0 else "RaceBadLabel")

static func _variation(l: Label, v: StringName) -> void:
	if l.theme_type_variation != v:
		l.theme_type_variation = v

static func _tenths(t: float) -> String:
	var n := int(t * 10.0 + 0.0001)
	return "%d:%02d.%d" % [n / 600, (n / 10) % 60, n % 10]

func _show_gaps() -> void:
	if arcade != null and not arcade.races():
		return
	var near := arcade.near_text(session.local_kart_id) if arcade != null else []
	if not near.is_empty():
		_write(ahead_label, near[0])
		_write(behind_label, near[1])
		return
	_write(ahead_label, _gap_line(model.ahead, model.gap_ahead, "-"))
	_write(behind_label, _gap_line(model.behind, model.gap_behind, "+"))

func _gap_line(id: int, gap: float, sign_text: String) -> String:
	if id == -1:
		return ""
	var who := _kart_name(id).left(RacePanel.TOWER_NAME)
	if arcade != null and not arcade.rival_note(id).is_empty():
		return "%s  %s" % [who, arcade.rival_note(id)]
	return who if is_nan(gap) or not model.go else "%s  %s%.1f" % [who, sign_text, gap]

func _show_speed() -> void:
	_write(speed_label, str(model.kmh))
	_write(gear_label, RedlineHudModel.gear_text(model.gear if model.go else 0))
	RedlineGauge.show_value(rev_gauge, model.rpm, 1.0 if model.rpm > RedlineGauge.REV["mark"] else 0.0)
	var hot := 0.6 + 0.3 * model.drive.burn_level if model.nitro_active else (0.25 if model.nitro >= 0.995 else 0.0)
	if touch != null:
		(touch as RedlineTouch).tap_again = model.tap_again
		RedlineGauge.show_burn((touch as RedlineTouch).ring, model.drive.burn_level, model.nitro_mark)
		RedlineGauge.show_value((touch as RedlineTouch).ring, model.nitro, hot)
	if nitro_bar.visible:
		nitro_bar.value = model.nitro

## Stopped or facing the wrong way: offer a way back (touch only; keyboards have the reset key).
func _show_reset(delta: float) -> void:
	var lost := model.go and not model.finished and not intro_hidden and card == null and model.respawn_in < 0.0
	_slow_for = _slow_for + delta if lost and model.kmh < RESET_KMH else 0.0
	reset_button.visible = touch != null and touch.visible and lost and (model.wrong_way or _slow_for >= RESET_AFTER)

func _on_reset_pressed() -> void:
	(touch as RedlineTouch).ask_reset(RESET_TICKS)
	_slow_for = 0.0

func _show_messages(delta: float) -> void:
	if popup_left > 0.0:
		popup_left -= delta
		notice.modulate.a = clampf(popup_left * 4.0, 0.0, 1.0)
		notice.visible = popup_left > 0.0
	_feed_left = maxf(0.0, _feed_left - delta)
	feed_label.modulate.a = clampf(_feed_left * 3.0, 0.0, 1.0)
	var w := ""
	if model.respawn_in >= 0.0:
		w = "BACK ON TRACK IN %.1f" % model.respawn_in if model.respawn_in > 0.0 else "BACK ON TRACK"
	elif model.wrong_way:
		w = "WRONG WAY"
	_write(warn, w)
	_write(hint, (ROCKET_TOUCH if touch != null and (touch as RedlineTouch).auto_throttle else ROCKET_KEYS) if not model.go and model.count > 0 else "")

## 3, 2, 1, GO: huge, one colour each, landing with a short pop.
func _show_count(delta: float) -> void:
	if model.go and not _was_go:
		_was_go = true
		_go_left = GO_SHOW
		_count_pop = POP_S
	_go_left = maxf(0.0, _go_left - delta)
	var n := model.count if not model.go else (0 if _go_left > 0.0 else -1)
	if not model.go and n == 0:
		n = -1  # still in the fly-by
	if n != _count_shown:
		_count_shown = n
		_count_pop = POP_S
		_write(count_label, "" if n < 0 or arcade != null and not arcade.races() else ("GO!" if n == 0 else str(n)))
		if n >= 0:
			count_label.self_modulate = COUNT_COLORS[n]
	_count_pop = maxf(0.0, _count_pop - delta)
	var f := _count_pop / POP_S
	count_label.scale = Vector2.ONE * (lerpf(1.0, POP, f) if not Prefs.reduced_motion() else 1.0)
	count_label.modulate.a = 1.0 if n != 0 else clampf(_go_left / GO_SHOW * 2.0, 0.0, 1.0)

# ---------------------------------------------------------------- race events, finish card, results

func _on_race_event(kind: String, a: Array) -> void:
	var me := session.local_kart_id
	if arcade != null and _on_arcade_event(kind, a, me):
		return
	if kind == "race_lap" and int(a[0]) == me:
		if model.finish_lap(float(a[2]), me):
			PlayerStats.add("records")
			show_popup("BEST LAP  %s" % RedlineHudModel.clock(model.last_lap))
		elif int(a[1]) == session.mode.def.race_laps - 1:
			show_popup("FINAL LAP")
	elif kind == "race_rocket" and int(a[0]) == me:
		show_popup("PERFECT START")
	elif kind == "race_wheelspin" and int(a[0]) == me:
		show_popup("WHEELSPIN")
	elif kind == "race_finish" and int(a[0]) == me:
		watch.callouts.clear()
		show_popup("FINISHED %s" % RacePanel.ordinal(int(a[1])).to_upper())
		_finish_wait = TUNING.card_after_s

## An arcade game's own news. True = nothing left for the race to say.
func _on_arcade_event(kind: String, a: Array, me: int) -> bool:
	if kind == "arcade_points" and int(a[0]) == me and float(a[2]) > 1.0:
		show_popup(arcade.gain_text(float(a[2])))
	elif kind == "free_trap" and int(a[0]) == me:
		show_popup("SPEED TRAP  %d KM/H  %s" % [roundi(float(a[1]) * RedlineMode.KMH), RedlineFreeRide.stars_text(int(a[2]))])
	elif kind == "arcade_heat":
		show_popup("HEAT %d   MORE PATROL CARS" % int(a[0]))
	elif kind == "race_lap" and (arcade is RedlineFreeRide or arcade is RedlineBlueLights):
		return true  # nobody counts laps here
	elif kind == "arcade_out" and int(a[0]) != me:
		feed("%s is out" % _kart_name(int(a[0])))
	elif kind == "race_finish" and int(a[0]) == me:
		watch.callouts.clear()
		show_popup(arcade.finish_text(me))
		_finish_wait = TUNING.card_after_s
		return true
	return false

## The result card: place, time, best lap, top speed, drift metres.
func open_card() -> void:
	_finish_wait = -1.0
	if card != null or _card_done:
		return
	card = RedlineFinishCard.new()
	card.result = watch.result()
	card.total = session.mode.standings().size()
	card.finished = model.finished
	card.closed.connect(_on_card_closed)
	_root.add_child(card)

func _on_card_closed() -> void:
	var r := card.result
	card.queue_free()
	card = null
	_card_done = true
	card_closed.emit(r)
	if not _round.is_empty():
		_open_results()
	elif session.is_host and Net.state == Net.State.OFFLINE and session.mode is RaceMode and model.finished:
		(session.mode as RaceMode).host_end()  # alone against rivals: no waiting for the last of them
	else:
		notice.text = WAITING
		notice.visible = true
		popup_left = INF

func _on_round_end(standings: Array, awards: Dictionary) -> void:
	if pause_menu != null and is_instance_valid(pause_menu):
		pause_menu.queue_free()
	_round = [standings, awards]
	if _card_done:
		_open_results()
	else:
		open_card()

func replaying() -> bool:
	return replay != null and replay.playing

func _open_results() -> void:
	if results != null:
		return
	popup_left = 0.0
	notice.visible = false
	if not ResourceLoader.exists(REWARDS_SCENE):
		super._on_round_end(_round[0], _round[1])
		return
	var r: Control = (load(REWARDS_SCENE) as PackedScene).instantiate()
	r.name = "Results"
	for v: Array in [["standings", _round[0]], ["awards", _round[1]], ["result", watch.result()], ["race_rows", (session.mode as RaceMode).race_rows()],
			["can_rematch", session.is_host], ["lan", Net.state != Net.State.OFFLINE]]:
		if v[0] in r:
			r.set(v[0], v[1])
	for s: Signal in [rematch_requested, menu_requested, lobby_requested]:
		if r.has_signal(s.get_name()):
			r.connect(s.get_name(), func() -> void: s.emit())
	if "can_replay" in r:
		r.set("can_replay", replay != null and replay.can_watch())
		if replay != null:
			r.connect("replay_requested", replay.start)
	results = r
	add_child(r)
	pause_button.visible = false
