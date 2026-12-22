class_name TouchControls
extends Control
## On-screen touch controls (SPEC §3): floating left-thumb stick (x = steer, y = throttle) and
## right-side Fire / Drift / Rear (toggle) / Look-back buttons. Multi-touch aware. Sizes in dp,
## laid out inside the display safe area. Placeholder drawing until the UI theme lands (M6).

signal layout_changed
signal button_selected(button: String)  ## edit mode: a button was picked up

const BASE_DPI := 160.0
const MIN_TARGET_DP := 48.0
## Control sizes and spacing in dp (density-independent pixels).
const SIZE_DP := {"fire": 104.0, "drift": 84.0, "rear": 64.0, "look_back": 56.0}
const MARGIN_DP := 20.0
const GAP_DP := 14.0
const STICK_RADIUS_DP := 64.0
const STICK_DEADZONE := 0.15  ## fraction of the stick radius that reads as zero
## Auto-gas (owner play-test: steering with one thumb stick bled off the throttle). Out of the
## deadzone the kart drives at full gas unless the stick points back past this, which brakes /
## reverses in proportion.
const STICK_BRAKE_Y := -0.35
const STEER_CURVE := 1.35  ## >1 = finer control near the centre
const SAFE_AREA_POLL_S := 0.5  ## re-check the safe area (180° rotation moves the notch without a resize)
const STICK_ZONE_WIDTH := 0.45  ## fraction of the safe area, left side
const STICK_ZONE_TOP := 0.3  ## stick zone starts this far down the safe area
const TILT_HINT := "Tilt to steer"  ## drawn in the stick zone when the phone steers
const TILT_HINT_SIZE := 0.3  ## hint font size, fraction of the stick radius
const LABELS := {"fire": "FIRE", "drift": "DRIFT", "rear": "REAR", "look_back": "BACK"}
const COLOR_IDLE := Color(1, 1, 1, 0.22)
const COLOR_ACTIVE := Color(1.0, 0.55, 0.15, 0.55)
const COLOR_ARMED := Color(0.2, 0.9, 1.0, 0.55)
const HIT_GRACE_DP := 16.0  ## touches this close outside a button still press it
const BUTTONS: PackedStringArray = ["fire", "drift", "rear", "look_back"]
const MIN_BUTTON_SCALE := 0.6
const MAX_BUTTON_SCALE := 1.6

## Tests only: pretend the display has this safe area (headless has no notch to test with).
static var test_safe_rect: Rect2 = Rect2()
var ui_scale: float = 1.0
var rear_toggle_mode: bool = true  ## false = Rear is held, not toggled
## Settings > Controls > Steering: Tilt. The stick then only drives and brakes (its x is ignored).
var tilt_steering: bool = false
var rects: Dictionary = {}
## Player layout (Settings > Controls): {"left_handed": bool, "opacity": float,
## "buttons": {name: {"offset": Vector2 (fraction of the safe area), "scale": float}}}.
var custom: Dictionary = {}
var fire_label: String = "":  ## what Fire will shoot (set by the HUD); drawn under FIRE
	set(v):
		if v != fire_label:
			fire_label = v
			queue_redraw()
var use_prefs: bool = true  ## read Prefs "touch"/"access" (editor previews set custom directly)
var edit_mode: bool = false  ## layout editor: touches move buttons instead of driving
var selected: String = ""
var _drag_index: int = -1
var _drag_grab: Vector2 = Vector2.ZERO

var _stick_index: int = -1
var _stick_center: Vector2 = Vector2.ZERO
var _stick_vec: Vector2 = Vector2.ZERO  ## -1..1 each axis, y up = forward
var _button_touch: Dictionary = {}  ## touch index -> button name
var _rear_armed: bool = false
var _fire_seen: bool = false
var _fire_tapped: bool = false  ## a Fire touch began since the last merge_into
var _last_safe: Rect2i
var _safe_poll: float = 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(relayout)
	if use_prefs:
		load_prefs()
		Prefs.changed.connect(func(section: String, _k: String) -> void:
			if use_prefs and (section == "touch" or section == "access"):
				load_prefs())
	relayout()

## Pull layout and hold/toggle choices from Prefs.
func load_prefs() -> void:
	custom = {"left_handed": bool(Prefs.get_value("touch", "left_handed")),
		"opacity": float(Prefs.get_value("touch", "opacity")),
		"buttons": (Prefs.get_value("touch", layout_key()) as Dictionary).duplicate(true)}
	rear_toggle_mode = bool(Prefs.get_value("access", "rear_toggle"))
	tilt_steering = str(Prefs.get_value("access", "steering")) == "tilt"
	relayout()

# 2.0: what another control set (RedlineTouch) changes; everything else is shared.
func button_names() -> PackedStringArray:
	return BUTTONS

func button_label(b: String) -> String:
	return LABELS[b]

## The Prefs "touch" key this control set's button layout is saved under.
func layout_key() -> String:
	return "buttons"

func default_layout(safe: Rect2, dpi: float, scale: float) -> Dictionary:
	return _default_layout(safe, dpi, scale)

func _process(delta: float) -> void:
	_safe_poll -= delta
	if _safe_poll <= 0.0:
		_safe_poll = SAFE_AREA_POLL_S
		var safe := DisplayServer.get_display_safe_area()
		if safe != _last_safe:
			relayout()

## Should touch controls show on this device?
static func wanted() -> bool:
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")

func relayout() -> void:
	var vp := get_viewport_rect().size if is_inside_tree() else size
	_last_safe = DisplayServer.get_display_safe_area()
	var safe := safe_rect(vp)
	var dpi := viewport_dpi(vp)
	rects = customise(default_layout(safe, dpi, ui_scale), button_names(), safe, dpi, custom)
	layout_changed.emit()
	queue_redraw()

## Display safe area converted to viewport coordinates (notches, rounded corners). The safe area is
## in screen pixels; the window may not start at the screen origin or cover the whole screen.
static func safe_rect(viewport_size: Vector2) -> Rect2:
	if test_safe_rect.has_area():
		return test_safe_rect
	var win_pos := Vector2(DisplayServer.window_get_position())
	var win_size := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if win_size.x <= 0.0 or win_size.y <= 0.0 or safe.size.x <= 0.0:
		return Rect2(Vector2.ZERO, viewport_size)
	var local := Rect2(safe.position - win_pos, safe.size).intersection(Rect2(Vector2.ZERO, win_size))
	if local.size.x <= 0.0 or local.size.y <= 0.0:
		return Rect2(Vector2.ZERO, viewport_size)
	var k := viewport_size / win_size
	return Rect2(local.position * k, local.size * k)

## Screen DPI expressed in viewport units: with canvas_items stretch the HUD is drawn at the base
## resolution and scaled to the screen, so physical DPI must be scaled by viewport/screen size.
static var dpi_override: float = 0.0  ## > 0: pretend the screen has this DPI (phone-layout screenshots)

static func viewport_dpi(viewport_size: Vector2) -> float:
	var dpi := dpi_override if dpi_override > 0.0 else float(DisplayServer.screen_get_dpi())
	var win := Vector2(DisplayServer.window_get_size())
	if win.x > 0.0 and viewport_size.x > 0.0:
		dpi *= viewport_size.x / win.x
	return dpi

static func dp_to_px(dp: float, dpi: float, scale: float) -> float:
	return dp * maxf(dpi, 72.0) / BASE_DPI * scale

## Pure layout: rects for "stick_zone", "fire", "drift", "rear", "look_back" inside `safe`.
## Buttons never shrink below 48 dp; if the right cluster would not fit, the scale is reduced
## towards that floor. `p_custom` applies the player's per-button offset/scale and the left-handed
## mirror (stick on the right, buttons on the left).
static func compute_layout(viewport_size: Vector2, safe: Rect2, dpi: float, scale: float,
		p_custom: Dictionary = {}) -> Dictionary:
	return customise(_default_layout(safe, dpi, scale), BUTTONS, safe, dpi, p_custom)

## The player's offsets, sizes and mirror applied to a default layout (`out`) with these buttons.
static func customise(out: Dictionary, names: PackedStringArray, safe: Rect2, dpi: float, p_custom: Dictionary) -> Dictionary:
	var min_px := dp_to_px(MIN_TARGET_DP, dpi, 1.0)
	var buttons: Dictionary = p_custom.get("buttons", {})
	for b: String in names:
		var r: Rect2 = out[b]
		var c: Dictionary = buttons.get(b, {})
		var k := clampf(float(c.get("scale", 1.0)), MIN_BUTTON_SCALE, MAX_BUTTON_SCALE)
		var sz := maxf(r.size.x * k, min_px)
		var center := r.get_center() + (c.get("offset", Vector2.ZERO) as Vector2) * safe.size
		r = Rect2(center - Vector2(sz, sz) * 0.5, Vector2(sz, sz))
		# Keep every button fully inside the safe area.
		r.position = r.position.clamp(safe.position, safe.end - r.size)
		out[b] = r
	if bool(p_custom.get("left_handed", false)):
		for key: String in out:
			if out[key] is Rect2:
				out[key] = mirror_rect(out[key], safe)
	return out

static func mirror_rect(r: Rect2, safe: Rect2) -> Rect2:
	return Rect2(Vector2(safe.position.x + safe.end.x - r.end.x, r.position.y), r.size)

static func _default_layout(safe: Rect2, dpi: float, scale: float) -> Dictionary:
	var s := scale
	var min_scale := MIN_TARGET_DP / SIZE_DP["look_back"]
	var cluster_w_dp: float = SIZE_DP["fire"] + SIZE_DP["drift"] + GAP_DP + MARGIN_DP * 2.0
	var stack_h_dp: float = MARGIN_DP * 2.0 + SIZE_DP["fire"] + SIZE_DP["rear"] + SIZE_DP["look_back"] + GAP_DP * 2.0
	while s > min_scale and (dp_to_px(cluster_w_dp, dpi, s) > safe.size.x * 0.5
			or dp_to_px(stack_h_dp, dpi, s) > safe.size.y):
		s *= 0.9
	s = maxf(s, min_scale)
	var px := func(dp: float) -> float: return dp_to_px(dp, dpi, s)
	var margin: float = px.call(MARGIN_DP)
	var gap: float = px.call(GAP_DP)
	var br := safe.end - Vector2(margin, margin)
	var out := {}
	var fire_sz: float = px.call(SIZE_DP["fire"])
	out["fire"] = Rect2(br - Vector2(fire_sz, fire_sz), Vector2(fire_sz, fire_sz))
	var drift_sz: float = px.call(SIZE_DP["drift"])
	out["drift"] = Rect2(Vector2((out["fire"] as Rect2).position.x - gap - drift_sz, br.y - drift_sz),
		Vector2(drift_sz, drift_sz))
	var rear_sz: float = px.call(SIZE_DP["rear"])
	out["rear"] = Rect2(Vector2(br.x - rear_sz, (out["fire"] as Rect2).position.y - gap - rear_sz),
		Vector2(rear_sz, rear_sz))
	var lb_sz: float = px.call(SIZE_DP["look_back"])
	out["look_back"] = Rect2(Vector2(br.x - lb_sz, safe.position.y + margin), Vector2(lb_sz, lb_sz))
	out["stick_zone"] = Rect2(Vector2(safe.position.x, safe.position.y + safe.size.y * STICK_ZONE_TOP),
		Vector2(safe.size.x * STICK_ZONE_WIDTH, safe.size.y * (1.0 - STICK_ZONE_TOP)))
	out["stick_radius"] = px.call(STICK_RADIUS_DP)
	return out

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_fire_tapped = false  # a tap just before hiding (pause, round end) must not fire on return

func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and handle_event(event):
		get_viewport().set_input_as_handled()

## Process a touch event; returns true if it hit a control. Public so tests can drive it.
func handle_event(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		return _touch(t.index, t.position, t.pressed)
	if event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if edit_mode and d.index == _drag_index:
			_edit_drag(d.position)
			return true
		if d.index == _stick_index:
			_update_stick(d.position)
			return true
	return false

# ---------------------------------------------------------------- layout editor

func _edit_touch(index: int, pos: Vector2, pressed: bool) -> bool:
	if not pressed:
		if index == _drag_index:
			_drag_index = -1
			return true
		return false
	for b: String in button_names():
		var r: Rect2 = rects.get(b, Rect2())
		if r.has_point(pos):
			_drag_index = index
			_drag_grab = pos - r.get_center()
			selected = b
			button_selected.emit(b)
			queue_redraw()
			return true
	return false

func _edit_drag(pos: Vector2) -> void:
	if selected.is_empty():
		return
	var vp := get_viewport_rect().size if is_inside_tree() else size
	var safe := safe_rect(vp)
	var want := pos - _drag_grab  # desired centre, in screen space
	if bool(custom.get("left_handed", false)):
		want.x = safe.position.x + safe.end.x - want.x
	var base: Rect2 = default_layout(safe, viewport_dpi(vp), ui_scale)[selected]
	var c: Dictionary = (custom.get("buttons", {}) as Dictionary).get(selected, {}).duplicate()
	c["offset"] = (want - base.get_center()) / safe.size
	_set_button_custom(selected, c)

## Edit-mode helpers (the Settings screen saves `custom` to Prefs).
func set_button_scale(button: String, k: float) -> void:
	var c: Dictionary = (custom.get("buttons", {}) as Dictionary).get(button, {}).duplicate()
	c["scale"] = clampf(k, MIN_BUTTON_SCALE, MAX_BUTTON_SCALE)
	_set_button_custom(button, c)

func button_scale(button: String) -> float:
	return float((custom.get("buttons", {}) as Dictionary).get(button, {}).get("scale", 1.0))

func _set_button_custom(button: String, c: Dictionary) -> void:
	if not custom.has("buttons"):
		custom["buttons"] = {}
	custom["buttons"][button] = c
	relayout()

func _touch(index: int, pos: Vector2, pressed: bool) -> bool:
	if edit_mode:
		return _edit_touch(index, pos, pressed)
	if not pressed:
		if index == _stick_index:
			_stick_index = -1
			_stick_vec = Vector2.ZERO
			queue_redraw()
			return true
		if _button_touch.has(index):
			var b: String = _button_touch[index]
			_button_touch.erase(index)
			if b == "rear" and not rear_toggle_mode:
				_rear_armed = false
			queue_redraw()
			return true
		return false
	# A thumb that lands just outside a button still counts (owner: Fire sometimes did nothing);
	# where grace zones overlap, the nearest button wins.
	var grace := dp_to_px(HIT_GRACE_DP, viewport_dpi(get_viewport_rect().size), 1.0) if is_inside_tree() else 0.0
	var best := ""
	var best_d := INF
	for b: String in button_names():
		var r: Rect2 = rects.get(b, Rect2())
		if r.size == Vector2.ZERO or not r.grow(grace).has_point(pos):
			continue
		var d := 0.0 if r.has_point(pos) else pos.distance_to(r.get_center())
		if d < best_d:
			best_d = d
			best = b
	if best != "":
		_button_touch[index] = best
		if best == "rear":
			_rear_armed = (not _rear_armed) if rear_toggle_mode else true
		if best == "fire":
			_fire_tapped = true  # reaches the next input frame even if released before it
		queue_redraw()
		return true
	if _stick_index == -1 and (rects.get("stick_zone", Rect2()) as Rect2).has_point(pos):
		_stick_index = index
		_stick_center = pos
		_stick_vec = Vector2.ZERO
		queue_redraw()
		return true
	return false

func _update_stick(pos: Vector2) -> void:
	var r: float = rects.get("stick_radius", 64.0)
	var off := (pos - _stick_center) / r
	var mag := minf(off.length(), 1.0)
	if mag < STICK_DEADZONE:
		_stick_vec = Vector2.ZERO
	else:
		# Rescale so output starts at 0 just outside the deadzone and reaches 1 at the rim.
		var scaled := off.normalized() * ((mag - STICK_DEADZONE) / (1.0 - STICK_DEADZONE))
		_stick_vec = Vector2(scaled.x, -scaled.y)
	queue_redraw()

## Text shown in the stick zone ("" = none).
func stick_hint() -> String:
	return TILT_HINT if tilt_steering else ""

func is_pressed(button: String) -> bool:
	return _button_touch.values().has(button)

## Write touch state into a frame. The stick overrides keyboard/gamepad axes while it is held.
func merge_into(f: InputFrame) -> void:
	if _stick_index != -1 and _stick_vec != Vector2.ZERO:
		if not tilt_steering:
			f.steer = signf(_stick_vec.x) * pow(absf(_stick_vec.x), STEER_CURVE)
		f.throttle = 1.0 if _stick_vec.y >= STICK_BRAKE_Y else _stick_vec.y
	var fire := is_pressed("fire") or _fire_tapped
	_fire_tapped = false
	f.fire = f.fire or fire
	f.drift = f.drift or is_pressed("drift")
	f.look_back = f.look_back or is_pressed("look_back")
	f.rear_modifier = f.rear_modifier or _rear_armed
	# A toggled Rear applies to one shot: disarm once that Fire press is released.
	if fire:
		_fire_seen = true
	elif _fire_seen:
		_fire_seen = false
		if rear_toggle_mode:
			_rear_armed = false

func _draw() -> void:
	var opacity := clampf(float(custom.get("opacity", 1.0)), 0.2, 1.0)
	for b: String in button_names():
		if not rects.has(b):
			continue
		var r: Rect2 = rects[b]
		var col := COLOR_ACTIVE if is_pressed(b) else COLOR_IDLE
		if b == "rear" and _rear_armed:
			col = COLOR_ARMED
		if edit_mode and b == selected:
			col = COLOR_ARMED
		col.a *= opacity
		draw_circle(r.get_center(), r.size.x * 0.5, col)
		draw_arc(r.get_center(), r.size.x * 0.5, 0.0, TAU, 48, Color(1, 1, 1, 0.5 * opacity), 2.0)
		var font := get_theme_default_font()
		var label: String = button_label(b)
		var fs := int(maxf(8.0, r.size.x * 0.22))
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var y_off := fs * 0.35 if not (b == "fire" and not fire_label.is_empty()) else 0.0
		draw_string(font, r.get_center() + Vector2(-w * 0.5, y_off), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, opacity))
		if b == "fire" and not fire_label.is_empty():
			var sfs := int(maxf(8.0, fs * 0.5))
			var sw := font.get_string_size(fire_label, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs).x
			draw_string(font, r.get_center() + Vector2(-sw * 0.5, fs * 0.9), fire_label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, Color(1, 1, 1, opacity))
	if edit_mode:
		var z: Rect2 = rects.get("stick_zone", Rect2())
		draw_rect(z, Color(1, 1, 1, 0.08 * opacity))
	var hint := stick_hint()
	if not hint.is_empty() and _stick_index == -1 and rects.has("stick_zone"):
		var font := get_theme_default_font()
		var hz: Rect2 = rects["stick_zone"]
		var hfs := int(maxf(8.0, float(rects.get("stick_radius", 64.0)) * TILT_HINT_SIZE))
		var hw := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hfs).x
		draw_string(font, hz.get_center() + Vector2(-hw * 0.5, hfs * 0.35), hint,
			HORIZONTAL_ALIGNMENT_LEFT, -1, hfs, Color(1, 1, 1, 0.5 * opacity))
	if _stick_index != -1:
		var radius: float = rects.get("stick_radius", 64.0)
		draw_circle(_stick_center, radius, COLOR_IDLE)
		draw_circle(_stick_center + Vector2(_stick_vec.x, -_stick_vec.y) * radius, radius * 0.4, COLOR_ACTIVE)
