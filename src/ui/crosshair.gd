class_name Crosshair
extends Control
## HUD crosshair (owner request): a reticle where Fire goes, a few metres ahead of the kart. With
## aim assist on and a rival in the assist cone, it jumps to that rival and shows lock brackets.
## Settings > Accessibility can hide it. Presentation only.

const AHEAD_M := 18.0  ## where the free reticle sits ahead of the kart
const AIM_HEIGHT := 0.7  ## m above the ground
const RADIUS := 11.0  ## px
const BRACKET := 22.0  ## px half-size of the lock brackets
const FREE_COLOR := Color(1, 1, 1, 0.8)
const LOCK_COLOR := Color(1.0, 0.54, 0.12)
const MARKER_TIME := 0.25  ## s a hit marker stays up
const MARKER_SIZE := Vector2(7.0, 15.0)  ## px: inner gap, outer end of each stroke (chip)
const MARKER_BIG := 1.5  ## size multiplier when a plate breaks
const MARKER_CHIP := Color(1, 1, 1, 0.95)
const MARKER_PLATE := Color(1.0, 0.45, 0.1)

var reload_fraction: float = 0.0  ## 0..1 while the turret reloads (ring around the reticle)
const RELOAD_COLOR := Color(1.0, 0.75, 0.3, 0.9)
var marker_left: float = 0.0  ## s left on the hit marker (tests read it)
var marker_big: bool = false

var session: MatchSession
var camera: Camera3D  ## null = the viewport's current camera
var _pos: Vector2 = Vector2.ZERO
var _locked: bool = false
var _show: bool = false

func setup(p_session: MatchSession) -> void:
	session = p_session
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_pref()
	session.combat.hit_landed.connect(func(_victim: int, attacker: int, _plates: int) -> void:
		_hit_marker(attacker, true))
	session.combat.chip_landed.connect(func(_victim: int, attacker: int) -> void:
		_hit_marker(attacker, false))
	Prefs.changed.connect(func(section: String, key: String) -> void:
		if section == "access" and (key == "crosshair" or key == ""):
			_apply_pref())

## Confirm the local player's hits: a white X for a pistol chip, a bigger orange X for a broken plate.
func _hit_marker(attacker: int, plate: bool) -> void:
	if session == null or attacker != session.local_kart_id or attacker == -1:
		return
	marker_big = plate or (marker_big and marker_left > 0.0)
	marker_left = MARKER_TIME
	Audio.play_ui("ui_tick")

func _apply_pref() -> void:
	visible = bool(Prefs.get_value("access", "crosshair"))

## The rival the crosshair is locked onto (the aim-assist target), or -1.
func lock_target() -> int:
	if session == null or session.local_kart_id == -1:
		return -1
	var rear := session.karts.has(session.local_kart_id) and \
		(session.karts[session.local_kart_id] as Kart).get_input().rear_modifier
	return session.combat.assist_target(session.local_kart_id, rear)

func _process(delta: float) -> void:
	marker_left = maxf(0.0, marker_left - delta)
	_show = false
	var cam := camera if camera != null else get_viewport().get_camera_3d()
	var me := session.local_kart_id if session != null else -1
	var hr := session.combat.hull(me) if me != -1 else null
	reload_fraction = clampf(1.0 - hr.reload_left / CombatSystem.SIDEARM_DEF.reload_time, 0.0, 1.0) \
		if hr != null and hr.reload_left > 0.0 else 0.0
	if not visible or cam == null or me == -1 or not session.karts.has(me):
		queue_redraw()
		return
	var h := session.combat.hull(me)
	if h == null or h.smashed:
		queue_redraw()
		return
	var k: Kart = session.karts[me]
	var t := lock_target()
	_locked = t != -1
	var world := (session.karts[t] as Kart).get_kart_position() if _locked else \
		k.get_kart_position() + k.forward_dir() * AHEAD_M
	world += Vector3.UP * AIM_HEIGHT
	if not cam.is_position_behind(world):
		_pos = cam.unproject_position(world)
		_show = true
	queue_redraw()

func _draw() -> void:
	if not _show:
		return
	var col := LOCK_COLOR if _locked else FREE_COLOR
	draw_arc(_pos, RADIUS, 0.0, TAU, 24, col, 2.0)
	draw_circle(_pos, 2.0, col)
	if reload_fraction > 0.0:  # reload ring fills clockwise around the reticle
		draw_arc(_pos, RADIUS + 7.0, -PI * 0.5, -PI * 0.5 + TAU * reload_fraction, 32, RELOAD_COLOR, 3.0)
	if marker_left > 0.0:
		var m := MARKER_SIZE * (MARKER_BIG if marker_big else 1.0)
		var mc := MARKER_PLATE if marker_big else MARKER_CHIP
		mc.a *= marker_left / MARKER_TIME
		for d in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			var dir := (d as Vector2).normalized()
			draw_line(_pos + dir * m.x, _pos + dir * m.y, mc, 3.0)
	if _locked:
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var c := _pos + Vector2(sx, sy) * BRACKET
				draw_line(c, c - Vector2(sx * 8.0, 0), col, 2.5)
				draw_line(c, c - Vector2(0, sy * 8.0), col, 2.5)
