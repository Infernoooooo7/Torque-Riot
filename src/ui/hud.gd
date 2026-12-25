class_name Hud
extends CanvasLayer
## In-match HUD (SPEC §9): timer, scores, kill feed, "SMASHED <name>!" popup, held weapon with its
## Flip-Fire hint, hull plates, respawn countdown, touch controls, and the results screen at round
## end. Styled by res://ui/theme.tres type variations (Hud*, PopupLabel, BannerLabel, CaptionLabel).

signal rematch_requested
signal menu_requested
signal leave_requested  ## Pause > Leave match
signal lobby_requested  ## Results > Back to lobby (LAN host)

const RESULTS_SCENE := "res://src/ui/results_screen.tscn"
const REDLINE_REWARDS := "res://src/redline/ui/rewards.tscn"  ## 2.0: place, credits, stars, what next
const PAUSE_SCENE := "res://src/ui/pause_menu.tscn"

const POPUP_SECONDS := 1.4
const HEAT_NOTICE := "Phone is hot — frame rate limited to %d"  ## heat guard, once per match

## Race gun rarity -> theme label style (tools/ui/build_theme.gd builds them from Rarity.COLORS).
const GUN_POPUP_STYLE := {"common": "PopupGunCommon", "rare": "PopupGunRare", "epic": "PopupGunEpic",
	"legendary": "PopupGunLegendary", "mythic": "PopupGunMythic"}
const GUN_HUD_STYLE := {"common": "HudGunCommon", "rare": "HudGunRare", "epic": "HudGunEpic",
	"legendary": "HudGunLegendary", "mythic": "HudGunMythic"}
var session: MatchSession
var touch: TouchControls
var popup: Label
var popup_left: float = 0.0
var results: Control
var pause_menu: Control
var pause_button: Button
var photo: PhotoMode  ## open photo mode (offline only), else null

var _timer: Label
var _scores: Label
var _feed: VBoxContainer
var _weapon: Label
var _plates: HudBar  ## the health bar (plates + pistol chips)
var health_bar: HudBar
var shield_bar: HudBar
var ammo_label: Label
const BAR_SIZE := Vector2(210, 20)
const SHIELD_BAR_SIZE := Vector2(210, 12)
const HEALTH_HIGH := Color(0.3, 0.9, 0.4)
const HEALTH_LOW := Color(0.95, 0.25, 0.15)
var _status: Label
var _speed: Label
var _feed_times: Array[float] = []
var minimap: Minimap
var threats: ThreatArrows
var crosshair: Crosshair
var banner: Label
var caption: Label
var race_panel: RacePanel  ## race mode only
var _banner_kind: String = ""
var _banner_left: float = 0.0
var _caption_left: float = 0.0
var _heat_noticed: bool = false

func setup(p_session: MatchSession, with_touch: bool) -> void:
	session = p_session
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_timer = _label(root, Vector2(24, 12), "HudTimer", "Timer")
	_speed = _label(root, Vector2(24, 56), "HudLabel", "Speed")
	_scores = _label(root, Vector2(0, 12), "HudLabel", "Scores")
	_scores.size = Vector2(280, 300)
	_scores.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feed = VBoxContainer.new()
	_feed.name = "KillFeed"
	_feed.size = Vector2(440, 160)
	root.add_child(_feed)
	popup = _label(root, Vector2.ZERO, "PopupLabel", "Popup")
	popup.size = Vector2(800, 80)
	popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.visible = false
	_weapon = _label(root, Vector2.ZERO, "HudWeapon", "Weapon")
	_weapon.size = Vector2(660, 60)
	_weapon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapon.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # 1.0.5: wraps when the buttons leave less room
	health_bar = HudBar.new()
	health_bar.name = "Plates"
	health_bar.caption = "HULL"
	health_bar.size = BAR_SIZE
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(health_bar)
	_plates = health_bar
	shield_bar = HudBar.new()
	shield_bar.name = "Shield"
	shield_bar.fill = CombatSystem.SHIELD_COLOR
	shield_bar.size = SHIELD_BAR_SIZE
	shield_bar.value = 0.0
	shield_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shield_bar)
	ammo_label = _label(root, Vector2.ZERO, "HudWeapon", "Ammo")
	_status = _label(root, Vector2.ZERO, "HudStatus", "Status")
	_status.size = Vector2(600, 50)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair = Crosshair.new()
	crosshair.name = "Crosshair"
	root.add_child(crosshair)
	crosshair.setup(session)
	threats = ThreatArrows.new()
	threats.name = "ThreatArrows"
	root.add_child(threats)
	threats.setup(session)
	minimap = Minimap.new()
	minimap.name = "Minimap"
	root.add_child(minimap)
	minimap.setup(session)
	minimap.position = Vector2(24, 132)
	banner = _label(root, Vector2.ZERO, "BannerLabel", "ShiftBanner")
	banner.size = Vector2(700, 46)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption = _label(root, Vector2.ZERO, "CaptionLabel", "Caption")
	caption.size = Vector2(700, 30)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	session.shifts.announced.connect(func(kind: String, secs: float) -> void:
		_banner_kind = kind
		_banner_left = secs)
	session.shifts.started.connect(func(kind: String, _d: float) -> void:
		_banner_kind = "now:" + kind
		_banner_left = 2.0)
	Audio.caption.connect(func(t: String) -> void:
		if not Prefs.captions_on():
			return
		caption.text = t
		_caption_left = 3.0)
	pause_button = Button.new()
	pause_button.name = "PauseButton"
	pause_button.text = "II"
	pause_button.theme_type_variation = "SmallButton"
	pause_button.custom_minimum_size = Vector2(64, 56)
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.pressed.connect(open_pause)
	root.add_child(pause_button)
	if with_touch:
		touch = TouchControls.new()
		root.add_child(touch)
	session.combat.kart_smashed.connect(_on_smash)
	session.combat.crate_taken.connect(func(_c: int, kart_id: int, w: StringName) -> void:
		if kart_id == session.local_kart_id and kart_id != -1:
			var wd := CombatSystem.weapon_def(w)
			if wd.gun:  # race guns: say how rare it is, in its colour
				show_popup("GOT %s %s!" % [wd.rarity.to_upper(), wd.display_name.to_upper()], GUN_POPUP_STYLE.get(wd.rarity, "PopupLabel"))
			else:
				show_popup("GOT %s!" % wd.display_name.to_upper()))
	session.combat.weapon_fired.connect(func(kart_id: int, w: StringName, _rear: bool) -> void:
		if kart_id == session.local_kart_id and kart_id != -1:
			var callout := CombatSystem.weapon_def(w).use_callout
			if not callout.is_empty():  # say what the crate item just did (owner: "items have no effect")
				show_popup(callout))
	session.mode.round_ended.connect(_on_round_end)
	GraphicsSettings.frame_cap_changed.connect(_on_frame_cap_changed)
	if GraphicsSettings.heat_limit() > 0:  # already hot when the match starts
		_on_frame_cap_changed(GraphicsSettings.effective_fps_cap(), GraphicsSettings.heat_limit())
	var stats := StatsTracker.new()  # the local player's stats and achievements (0.13.2)
	add_child(stats)
	stats.setup(session, self)
	if session.mode is RaceMode:
		race_panel = RacePanel.new()
		root.add_child(race_panel)
		race_panel.setup(session)
		if bool(session.settings.get("time_trial", false)):  # race your best lap's ghost
			var ghost := GhostLap.new()
			session.add_child(ghost)
			ghost.setup(session)

func _label(parent: Control, pos: Vector2, variation: String, node_name: String) -> Label:
	var l := Label.new()
	l.name = node_name
	l.position = pos
	l.theme_type_variation = variation
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _kart_name(id: int) -> String:
	return str(session.names.get(id, "?"))

func _on_smash(victim: int, attacker: int) -> void:
	feed("%s smashed %s" % [_kart_name(attacker), _kart_name(victim)] if attacker >= 0 \
		else "%s got wrecked" % _kart_name(victim))
	if attacker == session.local_kart_id and attacker != -1:
		show_popup("SMASHED %s!" % _kart_name(victim).to_upper())
	elif victim == session.local_kart_id:
		show_popup("SMASHED BY %s" % _kart_name(attacker).to_upper() if attacker >= 0 else "WRECKED")

## Heat guard: tell the player once per match that heat lowered the frame rate cap.
func _on_frame_cap_changed(_cap: int, heat_cap: int) -> void:
	if heat_cap <= 0 or _heat_noticed:
		return
	_heat_noticed = true
	feed(HEAT_NOTICE % heat_cap)

## A line in the feed (smashes; 1.0.24 race callouts), oldest dropped past the mode's limit.
func feed(line: String) -> void:
	var l := Label.new()
	l.text = line
	l.theme_type_variation = "HudLabel"
	_feed.add_child(l)
	_feed_times.append(session.mode.def.kill_feed_seconds)
	while _feed.get_child_count() > session.mode.def.kill_feed_size:
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()
		_feed_times.pop_front()

## `variation`: a theme label style (race gun pickups use their rarity's, e.g. "PopupGunEpic").
func show_popup(text: String, variation: String = "PopupLabel") -> void:
	popup.theme_type_variation = variation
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
## Everything sits inside the display safe area (notches, punch-hole cameras, rounded corners).
## 1.0.5: where the HUD's text blocks go, kept clear of every touch button. Touch controls are sized
## in dp (a quarter of a phone screen for FIRE), so fixed offsets put text under them. `touch` = the
## touch layout rects (empty without touch controls). Returns Rect2s: "left" (timer, hull, ammo, race
## place/lap, minimap), "scores", "feed", "weapon", "caption".
const LEFT_BLOCK := Vector2(430, 318)
const SCORES_BLOCK := Vector2(280, 124)
const FEED_BLOCK := Vector2(440, 160)
const WEAPON_BLOCK := Vector2(660, 80)
const CAPTION_BLOCK := Vector2(700, 30)
const EDGE := 24.0
const CLEAR := 12.0  ## gap kept between text and a button
const BOTTOM_BAND := 170.0  ## height of the strip the weapon hint and captions live in
const MIN_FEED_W := 300.0

static func text_layout(safe: Rect2, touch: Dictionary) -> Dictionary:
	var o := safe.position
	var buttons: Array[Rect2] = []
	for b: String in TouchControls.BUTTONS:
		if touch.has(b):
			buttons.append(touch[b])
	# Top-left column: past any button up there (the left-handed mirror puts BACK top-left).
	var left := Rect2(o + Vector2(EDGE, 0), LEFT_BLOCK)
	for r in buttons:
		if r.intersects(left):
			left.position.x = maxf(left.position.x, r.end.x + CLEAR)
	# Standings, top right: left of any button they would sit under.
	var scores := Rect2(Vector2(safe.end.x - EDGE - SCORES_BLOCK.x, o.y + 12), SCORES_BLOCK)
	for i in buttons.size():
		for r in buttons:
			if r.intersects(scores):
				scores.position.x = r.position.x - CLEAR - SCORES_BLOCK.x
	# Bottom strip: between the buttons on either side of the centre.
	var cx := safe.get_center().x
	var bottom := safe.end.y
	var band := Rect2(Vector2(o.x, bottom - BOTTOM_BAND), Vector2(safe.size.x, BOTTOM_BAND))
	var lo := o.x + EDGE
	var hi := safe.end.x - EDGE
	for r in buttons:
		if r.intersects(band):
			if r.get_center().x >= cx:
				hi = minf(hi, r.position.x - CLEAR)
			else:
				lo = maxf(lo, r.end.x + CLEAR)
	var ww := minf(WEAPON_BLOCK.x, hi - lo)
	var weapon := Rect2(Vector2(clampf(cx - ww * 0.5, lo, hi - ww), bottom - 110), Vector2(ww, WEAPON_BLOCK.y))
	var cw := minf(CAPTION_BLOCK.x, hi - lo)
	var caption := Rect2(Vector2(clampf(cx - cw * 0.5, lo, hi - cw), bottom - 150), Vector2(cw, CAPTION_BLOCK.y))
	# Kill feed: in the gap between the left column and the standings, else under the top bar.
	var fx0 := left.end.x + CLEAR
	var fx1 := scores.position.x - CLEAR
	var feed: Rect2
	if fx1 - fx0 >= MIN_FEED_W:
		var fw := minf(FEED_BLOCK.x, fx1 - fx0)
		feed = Rect2(Vector2(clampf(cx - fw * 0.5, fx0, fx1 - fw), o.y + 12), Vector2(fw, FEED_BLOCK.y))
	else:
		var fw2 := minf(FEED_BLOCK.x, safe.size.x - 2.0 * EDGE)
		feed = Rect2(Vector2(cx - fw2 * 0.5, left.end.y + CLEAR), Vector2(fw2, FEED_BLOCK.y))
	return {"left": left, "scores": scores, "feed": feed, "weapon": weapon, "caption": caption}

func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var safe := TouchControls.safe_rect(vp)
	var o := safe.position
	var cx := safe.position.x + safe.size.x * 0.5
	var lay := text_layout(safe, touch.rects if touch != null and touch.visible else {})
	var lx: float = (lay["left"] as Rect2).position.x
	_timer.position = Vector2(lx, o.y + 12)
	pause_button.position = Vector2(lx + 126, o.y + 12)  # beside the timer, clear of thumbs and the weapon hint
	_speed.position = Vector2(lx, o.y + 56)
	health_bar.position = Vector2(lx, o.y + 92)
	shield_bar.position = Vector2(lx, o.y + 92 + BAR_SIZE.y + 3)
	ammo_label.position = Vector2(lx + BAR_SIZE.x + 12, o.y + 86)
	minimap.position = Vector2(lx, o.y + 136)
	_scores.position = (lay["scores"] as Rect2).position
	_scores.size = SCORES_BLOCK
	_feed.position = (lay["feed"] as Rect2).position
	_feed.size = (lay["feed"] as Rect2).size
	popup.position = Vector2(cx - popup.size.x * 0.5, o.y + safe.size.y * 0.28)
	_status.position = Vector2(cx - _status.size.x * 0.5, o.y + safe.size.y * 0.5 + 40)
	var wr: Rect2 = lay["weapon"]
	_weapon.size = Vector2(wr.size.x, 0.0)  # height follows the wrapped text
	_weapon.position = Vector2(wr.position.x, wr.end.y - maxf(_weapon.get_combined_minimum_size().y, 60.0) - 20.0)
	banner.position = Vector2(cx - banner.size.x * 0.5, o.y + 150)
	var cr: Rect2 = lay["caption"]
	caption.position = cr.position
	caption.size = cr.size
	if race_panel != null:
		race_panel.layout(safe, lx - o.x - EDGE)

func _process(delta: float) -> void:
	if session == null or session.mode == null:
		return
	_layout()
	var race := session.mode as RaceMode
	var t := int(ceil(session.mode.time_left)) if race == null else int(race.race_time)  # a race counts up
	_timer.text = "%d:%02d" % [t / 60, t % 60]
	var lines: PackedStringArray = []
	if race != null and race_panel != null:
		lines = race_panel.tower_lines()  # 1.0.14: the cars around you, with their gaps
	else:
		var rows := session.mode.standings()
		for i in mini(4, rows.size()):
			var r: Array = rows[i]
			lines.append("%s  %d" % [r[1], r[2]] if race == null else "%d. %s" % [i + 1, r[1]])
	_scores.text = "\n".join(lines)
	if popup_left > 0.0:
		popup_left -= delta
		popup.visible = popup_left > 0.0
	if _banner_left > 0.0:
		_banner_left -= delta
		if _banner_kind.begins_with("now:"):
			banner.text = session.arena.theme.shift_label(_banner_kind.substr(4))
		else:
			banner.text = "%s: %s in %d" % [session.arena.theme.shift_title, session.arena.theme.shift_label(_banner_kind),
				int(ceil(_banner_left))]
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
		health_bar.value = 0.0
		shield_bar.value = 0.0
		ammo_label.text = ""
		_status.text = "SPECTATING" if me == -1 else ""
		return
	var k: Kart = session.karts.get(me)
	if k != null:
		_speed.text = "%d km/h%s" % [int(round(k.get_speed() * 3.6)), ("  DRIFT T%d" % k.drift_tier if k.drift_tier > 0 else "  DRIFT") if k.is_drifting() else ""]
	health_bar.value = session.combat.health(me)
	health_bar.fill = HEALTH_LOW.lerp(HEALTH_HIGH, health_bar.value)
	shield_bar.value = h.shield_hp if not h.is_shielded() else 1.0
	shield_bar.visible = shield_bar.value > 0.0
	var gun := CombatSystem.weapon_def(h.weapon) if h.weapon != &"" else null
	if gun != null and gun.gun:
		ammo_label.text = "%d" % h.gun_ammo  # the crate gun's own rounds
	elif not session.mode.def.sidearm:
		ammo_label.text = ""
	elif h.ammo <= 0:
		ammo_label.text = "RELOADING %.1f" % h.reload_left
	else:
		ammo_label.text = "%d / %d" % [h.ammo, h.mag_size]
	_weapon.theme_type_variation = "HudWeapon"  # a gun below swaps in its rarity style
	var held := h.weapon if h.weapon != &"" else (CombatSystem.SIDEARM_ID if session.mode.def.sidearm else &"")
	if held != &"":
		var d := CombatSystem.weapon_def(held)
		_weapon.text = "%s\nFIRE: %s   ·   REAR + FIRE: %s" % [d.display_name, d.hint_forward, d.hint_rear]
		if d.gun:
			_weapon.text = "%s · %s\n%s" % [d.display_name, d.rarity.to_upper(), d.hint_forward]
			_weapon.theme_type_variation = GUN_HUD_STYLE.get(d.rarity, "HudWeapon")
		if h.weapon == &"":  # short: the pistol needs no manual, the crates do
			_weapon.text = "%s  ·  green light beams = crate weapons" % d.display_name
	else:
		_weapon.text = "Drive through a green light beam for a weapon"
	if touch != null:
		touch.fire_label = CombatSystem.weapon_def(held).display_name if held != &"" else ""
	if h.eliminated:
		_status.text = "OUT OF LIVES — SPECTATING"
	elif h.smashed:
		_status.text = "RESPAWN IN %.1f" % h.respawn_left
	elif h.is_shielded():
		_status.text = "SHIELD"
	else:
		_status.text = ""

func _on_round_end(standings: Array, awards: Dictionary) -> void:
	if pause_menu != null and is_instance_valid(pause_menu):
		pause_menu.queue_free()
	var r: Screen = load(REDLINE_REWARDS if session.redline() else RESULTS_SCENE).instantiate()
	r.name = "Results"
	r.set("standings", standings)
	r.set("awards", awards)
	r.set("can_rematch", session.is_host)
	if session.mode is RaceMode:
		r.set("race_rows", (session.mode as RaceMode).race_rows())
	if session.mode is RaceMode and RaceMode.load_cup(session.settings) != null:
		r.set("cup_title", RaceMode.cup_title(session.settings))
		r.set("cup_rows", RaceMode.cup_rows(session.settings, standings))
		r.set("cup_final", RaceMode.is_last_cup_race(session.settings))
	if session.settings.has("daily_date"):  # Daily Challenge: the day's best and the gold verdict
		r.set("daily_lines", DailyChallenge.result_lines(session.settings))
	r.set("lan", Net.state != Net.State.OFFLINE)
	r.connect("rematch_requested", func() -> void: rematch_requested.emit())
	r.connect("menu_requested", func() -> void: menu_requested.emit())
	r.connect("lobby_requested", func() -> void: lobby_requested.emit())
	results = r
	add_child(r)
	pause_button.visible = false
	if touch != null:
		touch.visible = false  # nothing left to drive: no thumb zones under the results' buttons

const HOWTO_SCENE := "res://src/ui/how_to_play.tscn"
var how_to: Control

## Controls card (first Practice runs, Pause > How to play). Pauses only offline.
func open_how_to_play() -> void:
	if how_to != null and is_instance_valid(how_to):
		return
	var h: Screen = load(HOWTO_SCENE).instantiate()
	h.set("pauses", Net.state == Net.State.OFFLINE)
	how_to = h
	add_child.call_deferred(h)

## An offline match stands still for an open card.
func holds_match() -> bool:
	return Net.state == Net.State.OFFLINE and (is_instance_valid(how_to) or is_instance_valid(pause_menu))

## Pause overlay (Esc / Start / the II button). Practice pauses; LAN keeps running.
func open_pause() -> void:
	if pause_menu != null and is_instance_valid(pause_menu) or results != null or photo != null:
		return
	var p: Screen = load(PAUSE_SCENE).instantiate()
	p.set("lan", Net.state != Net.State.OFFLINE)
	p.connect("leave_requested", func() -> void: leave_requested.emit())
	p.connect("photo_requested", open_photo_mode)
	pause_menu = p
	add_child(p)

## Photo mode (Pause > Photo): only in an offline match (practice, time trial, races vs bots) with
## a car to look at; a LAN match never pauses for one player.
func can_open_photo(net_state: int = Net.state) -> bool:
	return net_state == Net.State.OFFLINE and results == null and photo == null \
		and session != null and session.karts.has(session.local_kart_id)

func open_photo_mode() -> void:
	if not can_open_photo():
		return
	var pm := PhotoMode.new()
	pm.setup(session, session.karts[session.local_kart_id])
	pm.exited.connect(func() -> void:
		photo = null
		visible = true)
	photo = pm
	visible = false  # HUD and touch controls out of the shot
	session.add_child(pm)

## Android back gesture during a match opens Pause (menus handle their own Back); in photo mode it
## leaves photo mode.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and session != null and photo != null:
		photo.exit.call_deferred()  # the notification is still propagating through the tree
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and session != null and Screen.top() == null:
		open_pause.call_deferred()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and (pause_menu == null or not is_instance_valid(pause_menu)):
		get_viewport().set_input_as_handled()
		open_pause()
