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
const PAUSE_SCENE := "res://src/ui/pause_menu.tscn"

const POPUP_SECONDS := 1.4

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
	var line := "%s smashed %s" % [_kart_name(attacker), _kart_name(victim)] if attacker >= 0 \
		else "%s got wrecked" % _kart_name(victim)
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
	if attacker == session.local_kart_id and attacker != -1:
		show_popup("SMASHED %s!" % _kart_name(victim).to_upper())
	elif victim == session.local_kart_id:
		show_popup("SMASHED BY %s" % _kart_name(attacker).to_upper() if attacker >= 0 else "WRECKED")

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
func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var safe := TouchControls.safe_rect(vp)
	var o := safe.position
	var cx := safe.position.x + safe.size.x * 0.5
	var bottom := safe.end.y
	_timer.position = o + Vector2(24, 12)
	pause_button.position = o + Vector2(150, 12)  # beside the timer, clear of thumbs and the weapon hint
	_speed.position = o + Vector2(24, 56)
	health_bar.position = o + Vector2(24, 92)
	shield_bar.position = o + Vector2(24, 92 + BAR_SIZE.y + 3)
	ammo_label.position = o + Vector2(24 + BAR_SIZE.x + 12, 86)
	minimap.position = o + Vector2(24, 136)
	_scores.position = Vector2(safe.end.x - _scores.size.x - 96, o.y + 12)  # left of the top-right BACK button
	_feed.position = Vector2(cx - _feed.size.x * 0.5, o.y + 12)
	popup.position = Vector2(cx - popup.size.x * 0.5, o.y + safe.size.y * 0.28)
	_status.position = Vector2(cx - _status.size.x * 0.5, o.y + safe.size.y * 0.5 + 40)
	_weapon.position = Vector2(cx - _weapon.size.x * 0.5, bottom - 110)
	banner.position = Vector2(cx - banner.size.x * 0.5, o.y + 150)
	caption.position = Vector2(cx - caption.size.x * 0.5, bottom - 150)
	if race_panel != null:
		race_panel.layout(safe)

func _process(delta: float) -> void:
	if session == null or session.mode == null:
		return
	_layout()
	var race := session.mode as RaceMode
	var t := int(ceil(session.mode.time_left)) if race == null else int(race.race_time)  # a race counts up
	_timer.text = "%d:%02d" % [t / 60, t % 60]
	var rows := session.mode.standings()
	var lines: PackedStringArray = []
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
	var r: Screen = load(RESULTS_SCENE).instantiate()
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
	r.set("lan", Net.state != Net.State.OFFLINE)
	r.connect("rematch_requested", func() -> void: rematch_requested.emit())
	r.connect("menu_requested", func() -> void: menu_requested.emit())
	r.connect("lobby_requested", func() -> void: lobby_requested.emit())
	results = r
	add_child(r)
	pause_button.visible = false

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

## Pause overlay (Esc / Start / the II button). Practice pauses; LAN keeps running.
func open_pause() -> void:
	if pause_menu != null and is_instance_valid(pause_menu) or results != null:
		return
	var p: Screen = load(PAUSE_SCENE).instantiate()
	p.set("lan", Net.state != Net.State.OFFLINE)
	p.connect("leave_requested", func() -> void: leave_requested.emit())
	pause_menu = p
	add_child(p)

## Android back gesture during a match opens Pause (menus handle their own Back).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and session != null and Screen.top() == null:
		open_pause.call_deferred()  # the notification is still propagating through the tree

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and (pause_menu == null or not is_instance_valid(pause_menu)):
		get_viewport().set_input_as_handled()
		open_pause()
