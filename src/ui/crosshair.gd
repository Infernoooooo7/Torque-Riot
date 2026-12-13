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
	Prefs.changed.connect(func(section: String, key: String) -> void:
		if section == "access" and (key == "crosshair" or key == ""):
			_apply_pref())

func _apply_pref() -> void:
	visible = bool(Prefs.get_value("access", "crosshair"))

## The rival the crosshair is locked onto (the aim-assist target), or -1.
func lock_target() -> int:
	if session == null or session.local_kart_id == -1:
		return -1
	var rear := session.karts.has(session.local_kart_id) and \
		(session.karts[session.local_kart_id] as Kart).get_input().rear_modifier
	return session.combat.assist_target(session.local_kart_id, rear)

func _process(_delta: float) -> void:
	_show = false
	var cam := camera if camera != null else get_viewport().get_camera_3d()
	var me := session.local_kart_id if session != null else -1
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
	if _locked:
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var c := _pos + Vector2(sx, sy) * BRACKET
				draw_line(c, c - Vector2(sx * 8.0, 0), col, 2.5)
				draw_line(c, c - Vector2(0, sy * 8.0), col, 2.5)
