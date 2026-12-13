class_name Hud
extends CanvasLayer
## In-match HUD (SPEC §9): timer, scores, kill feed, "SMASHED <name>!" popup, held weapon with its
## Flip-Fire hint, hull plates, respawn countdown, touch controls, and the results screen at round
## end. Placeholder styling until the theme lands in M6.

signal rematch_requested
signal menu_requested

const POPUP_SECONDS := 1.4

var session: MatchSession
var touch: TouchControls
var popup: Label
var popup_left: float = 0.0
var results: Control

var _timer: Label
var _scores: Label
var _feed: VBoxContainer
var _weapon: Label
var _plates: Label
var _status: Label
var _speed: Label
var _feed_times: Array[float] = []
var minimap: Minimap
var banner: Label
var caption: Label
var _banner_kind: String = ""
var _banner_left: float = 0.0
var _caption_left: float = 0.0

func setup(p_session: MatchSession, with_touch: bool) -> void:
	session = p_session
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_timer = _label(root, Vector2(24, 12), 34, "Timer")
	_speed = _label(root, Vector2(24, 56), 20, "Speed")
	_scores = _label(root, Vector2(0, 12), 20, "Scores")
	_scores.size = Vector2(280, 300)
	_scores.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feed = VBoxContainer.new()
	_feed.name = "KillFeed"
	_feed.size = Vector2(440, 160)
	root.add_child(_feed)
	popup = _label(root, Vector2.ZERO, 54, "Popup")
	popup.size = Vector2(800, 80)
	popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.add_theme_color_override("font_color", Color(1.0, 0.55, 0.12))
	popup.visible = false
	_weapon = _label(root, Vector2.ZERO, 22, "Weapon")
	_weapon.size = Vector2(660, 60)
	_weapon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_plates = _label(root, Vector2(24, 92), 24, "Plates")
	_status = _label(root, Vector2.ZERO, 30, "Status")
	_status.size = Vector2(600, 50)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	minimap = Minimap.new()
	minimap.name = "Minimap"
	root.add_child(minimap)
	minimap.setup(session)
	minimap.position = Vector2(24, 132)
	banner = _label(root, Vector2.ZERO, 30, "ShiftBanner")
	banner.size = Vector2(700, 46)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_color_override("font_color", Color(1.0, 0.55, 0.12))
	caption = _label(root, Vector2.ZERO, 18, "Caption")
	caption.size = Vector2(700, 30)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	session.shifts.announced.connect(func(kind: String, secs: float) -> void:
		_banner_kind = kind
		_banner_left = secs)
	session.shifts.started.connect(func(kind: String, _d: float) -> void:
		_banner_kind = "now:" + kind
		_banner_left = 2.0)
	Audio.caption.connect(func(t: String) -> void:
		caption.text = t
		_caption_left = 3.0)
	if with_touch:
		touch = TouchControls.new()
		root.add_child(touch)
	session.combat.kart_smashed.connect(_on_smash)
	session.mode.round_ended.connect(_on_round_end)

func _label(parent: Control, pos: Vector2, font_size: int, node_name: String) -> Label:
	var l := Label.new()
	l.name = node_name
	l.position = pos
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _kart_name(id: int) -> String:
	return str(session.names.get(id, "?"))

func _on_smash(victim: int, attacker: int) -> void:
	var line := "%s smashed %s" % [_kart_name(attacker), _kart_name(victim)] if attacker >= 0 \
		else "%s got wrecked" % _kart_name(victim)
	var l := Label.new()
	l.text = line
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	_feed.add_child(l)
	_feed_times.append(session.mode.def.kill_feed_seconds)
	while _feed.get_child_count() > session.mode.def.kill_feed_size:
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()
		_feed_times.pop_front()
	if attacker == session.local_kart_id and attacker != -1:
		show_popup("SMASHED %s!" % _kart_name(victim).to_upper())
	elif victim == session.local_kart_id:
		show_popup("SMASHED BY %s" % _kart_name(attacker).to_upper() if attacker >= 0 else "WRECKED")

func show_popup(text: String) -> void:
	popup.text = text
	popup.visible = true
	popup_left = POPUP_SECONDS

func kill_feed_lines() -> PackedStringArray:
	var out: PackedStringArray = []
	for c in _feed.get_children():
		if not c.is_queued_for_deletion():
			out.append((c as Label).text)
	return out

## Place the centred/right-aligned pieces for the current viewport size (works with any aspect).
func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	_scores.position = Vector2(vp.x - _scores.size.x - 96, 12)  # left of the top-right BACK button
	_feed.position = Vector2((vp.x - _feed.size.x) * 0.5, 12)
	popup.position = Vector2((vp.x - popup.size.x) * 0.5, vp.y * 0.28)
	_status.position = Vector2((vp.x - _status.size.x) * 0.5, vp.y * 0.5 + 40)
	_weapon.position = Vector2((vp.x - _weapon.size.x) * 0.5, vp.y - 110)
	banner.position = Vector2((vp.x - banner.size.x) * 0.5, 150)
	caption.position = Vector2((vp.x - caption.size.x) * 0.5, vp.y - 150)

func _process(delta: float) -> void:
	if session == null or session.mode == null:
		return
	_layout()
	var t := int(ceil(session.mode.time_left))
	_timer.text = "%d:%02d" % [t / 60, t % 60]
	var rows := session.mode.standings()
	var lines: PackedStringArray = []
	for r: Array in rows.slice(0, 4):
		lines.append("%s  %d" % [r[1], r[2]])
	_scores.text = "\n".join(lines)
	if popup_left > 0.0:
		popup_left -= delta
		popup.visible = popup_left > 0.0
	if _banner_left > 0.0:
		_banner_left -= delta
		if _banner_kind.begins_with("now:"):
			banner.text = HarborShifts.DISPLAY.get(_banner_kind.substr(4), "")
		else:
			banner.text = "HARBOR SHIFT: %s in %d" % [HarborShifts.DISPLAY.get(_banner_kind, ""), int(ceil(_banner_left))]
	else:
		banner.text = ""
	if _caption_left > 0.0:
		_caption_left -= delta
		if _caption_left <= 0.0:
			caption.text = ""
	for i in range(_feed_times.size() - 1, -1, -1):
		_feed_times[i] -= delta
		if _feed_times[i] <= 0.0 and i < _feed.get_child_count():
			var c := _feed.get_child(i)
			_feed.remove_child(c)
			c.queue_free()
			_feed_times.remove_at(i)
	var me := session.local_kart_id
	var h := session.combat.hull(me) if me != -1 else null
	if h == null:
		_weapon.text = ""
		_plates.text = ""
		_status.text = "SPECTATING" if me == -1 else ""
		return
	var k: Kart = session.karts.get(me)
	if k != null:
		_speed.text = "%d km/h%s" % [int(round(k.get_speed() * 3.6)), ("  DRIFT T%d" % k.drift_tier if k.drift_tier > 0 else "  DRIFT") if k.is_drifting() else ""]
	_plates.text = "HULL " + "■".repeat(h.plates) + "□".repeat(maxi(0, h.max_plates - h.plates))
	if h.weapon != &"":
		var d := CombatSystem.weapon_def(h.weapon)
		_weapon.text = "%s\nFIRE: %s   ·   REAR + FIRE: %s" % [d.display_name, d.hint_forward, d.hint_rear]
	else:
		_weapon.text = "Grab a green Scrap Crate"
	if h.eliminated:
		_status.text = "OUT OF LIVES — SPECTATING"
	elif h.smashed:
		_status.text = "RESPAWN IN %.1f" % h.respawn_left
	elif h.is_shielded():
		_status.text = "SHIELD"
	else:
		_status.text = ""

func _on_round_end(standings: Array, awards: Dictionary) -> void:
	results = Control.new()
	results.name = "Results"
	results.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(results)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.035, 0.05, 0.85)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	results.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	results.add_child(center)
	var v := UiKit.vbox(center, 10)
	var title := UiKit.label(v, "ROUND OVER")
	title.add_theme_font_size_override("font_size", 44)
	var podium := HBoxContainer.new()
	podium.name = "Podium"
	podium.alignment = BoxContainer.ALIGNMENT_CENTER
	podium.add_theme_constant_override("separation", 24)
	v.add_child(podium)
	var places := ["2nd", "1st", "3rd"]
	var order := [1, 0, 2]
	for i in 3:
		var idx: int = order[i]
		if idx >= standings.size():
			continue
		var row: Array = standings[idx]
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_END
		var name_l := Label.new()
		name_l.text = "%s\n%d" % [row[1], row[2]]
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(name_l)
		var block := ColorRect.new()
		block.custom_minimum_size = Vector2(140, [120, 170, 90][i])
		block.color = [Color(0.6, 0.62, 0.66), Color(1.0, 0.6, 0.15), Color(0.55, 0.35, 0.2)][i]
		col.add_child(block)
		var place := Label.new()
		place.text = places[i]
		place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(place)
		podium.add_child(col)
	for award: String in awards:
		UiKit.label(v, "%s — %s" % [award, awards[award]])
	var rematch := UiKit.button(v, "Rematch", func() -> void: rematch_requested.emit(), "Rematch")
	var menu := UiKit.button(v, "Menu", func() -> void: menu_requested.emit(), "Menu")
	rematch.visible = session.is_host
	UiKit.chain_focus([rematch, menu] if rematch.visible else [menu])
	(rematch if rematch.visible else menu).grab_focus.call_deferred()
