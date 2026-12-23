class_name RedlineTouch
extends TouchControls
## REDLINE's thumbs: two arrows that never move steer (2.0.2; or a stick with a fixed base, or tilt), the gas
## is automatic, and the right thumb has a big NITRO, DRIFT and a BRAKE. It still only fills InputFrames: nitro = `fire`, brake =
## throttle -1. On the grid the gas waits for the lights: holding NITRO revs the engine (and times a
## rocket start). With auto-accelerate off (Settings > Controls) there is a GAS button.

const NAMES: PackedStringArray = ["fire", "drift", "brake", "gas", "left", "right"]  ## every button there can be
const ARROWS: PackedStringArray = ["left", "right"]
const STYLES: PackedStringArray = ["arrows", "stick", "auto"]  ## Prefs access/redline_steer
const NAME_LABELS := {"fire": "NITRO", "drift": "DRIFT", "brake": "BRAKE", "gas": "GAS", "left": "LEFT", "right": "RIGHT"}
const AGAIN_LABELS := {RedlineCar.SURGE: "TAP!", RedlineCar.BLAST: "BLAST"}
const R_SIZE_DP := {"fire": 108.0, "drift": 88.0, "brake": 64.0, "gas": 80.0, "left": 100.0, "right": 100.0}
const RING_GROW := 1.16  ## the nitro ring's box, as a share of the button
const ICON_LINE := 0.05  ## icon stroke, share of the button
const FILL_IDLE := Color(0.055, 0.067, 0.094, 0.62)
const FILL_NITRO := Color(0.06, 0.32, 0.4, 0.72)
const FILL_PRESSED := {"fire": Color(0.1, 0.62, 0.8, 0.85), "drift": Color(1.0, 0.54, 0.12, 0.8), "brake": Color(0.85, 0.16, 0.12, 0.8),
	"gas": Color(0.2, 0.7, 0.35, 0.8), "left": Color(1, 1, 1, 0.42), "right": Color(1, 1, 1, 0.42)}
const RIM := {"fire": Color(0.18, 0.9, 1.0, 0.9), "drift": Color(1.0, 0.62, 0.25, 0.85), "brake": Color(1.0, 0.45, 0.4, 0.75),
	"gas": Color(0.4, 0.95, 0.55, 0.8), "left": Color(1, 1, 1, 0.55), "right": Color(1, 1, 1, 0.55)}

var auto_throttle: bool = true
var steer_style: String = "arrows":  ## one of STYLES
	set(v):
		if v != steer_style:
			steer_style = v
			relayout()
var copilot: RedlineCopilot  ## drives in the "auto" style (the HUD sets it)
var racing: bool = false  ## the lights are out (the HUD sets it): the automatic gas may go down
var tap_again: int = 0:  ## what a second tap on NITRO would be right now (the button says so)
	set(v):
		if v != tap_again:
			tap_again = v
			queue_redraw()
var _reset_ticks: int = 0
var ring: ColorRect  ## the nitro tank round the NITRO button (RedlineGauge shader)

func _ready() -> void:
	ring = RedlineGauge.make(RedlineGauge.NITRO_RING)
	ring.name = "NitroRing"
	add_child(ring)
	layout_changed.connect(_place_ring)
	super._ready()

func load_prefs() -> void:
	auto_throttle = bool(Prefs.get_value("access", "auto_throttle"))
	steer_style = str(Prefs.get_value("access", "redline_steer"))
	super.load_prefs()

func arrows() -> bool:
	return steer_style != "stick" and not tilt_steering

func button_names() -> PackedStringArray:
	var out: PackedStringArray = ["fire", "drift", "brake"]
	if not auto_throttle:
		out.append("gas")
	if arrows():
		out.append_array(ARROWS)
	return out

func button_label(b: String) -> String:
	return AGAIN_LABELS[tap_again] if b == "fire" and tap_again != 0 else NAME_LABELS[b]

func layout_key() -> String:
	return "buttons_redline"

func default_layout(safe: Rect2, dpi: float, scale: float) -> Dictionary:
	var out := layout_for(safe, dpi, scale)
	if bool(custom.get("left_handed", false)):  # the mirror swaps sides; left must stay left of right
		var l: Rect2 = out["left"]
		out["left"] = out["right"]
		out["right"] = l
	var shown := button_names()
	for b in NAMES:
		if not shown.has(b):
			out.erase(b)
	return out

## NITRO in the corner, DRIFT beside it, BRAKE above it: one thumb rolls between them. The arrows sit side
## by side in the other corner, GAS (when there is one) above DRIFT.
static func layout_for(safe: Rect2, dpi: float, scale: float) -> Dictionary:
	var s := scale
	var least := MIN_TARGET_DP / float(R_SIZE_DP["brake"])
	var wide: float = R_SIZE_DP["fire"] + R_SIZE_DP["drift"] + GAP_DP + MARGIN_DP * 2.0
	var tall: float = R_SIZE_DP["fire"] + R_SIZE_DP["brake"] + GAP_DP + MARGIN_DP * 2.0
	var steer_wide: float = R_SIZE_DP["left"] + R_SIZE_DP["right"] + GAP_DP + MARGIN_DP * 2.0
	while s > least and (dp_to_px(maxf(wide, steer_wide), dpi, s) > safe.size.x * 0.5 or dp_to_px(tall, dpi, s) > safe.size.y):
		s *= 0.9
	s = maxf(s, least)
	var margin := dp_to_px(MARGIN_DP, dpi, s)
	var gap := dp_to_px(GAP_DP, dpi, s)
	var br := safe.end - Vector2(margin, margin)
	var n := Vector2.ONE * dp_to_px(R_SIZE_DP["fire"], dpi, s)
	var d := Vector2.ONE * dp_to_px(R_SIZE_DP["drift"], dpi, s)
	var b := Vector2.ONE * dp_to_px(R_SIZE_DP["brake"], dpi, s)
	var g := Vector2.ONE * dp_to_px(R_SIZE_DP["gas"], dpi, s)
	var a := Vector2.ONE * dp_to_px(R_SIZE_DP["left"], dpi, s)
	var bl := Vector2(safe.position.x + margin, br.y)
	var radius := dp_to_px(STICK_RADIUS_DP, dpi, s)
	return {"fire": Rect2(br - n, n),
		"gas": Rect2(Vector2(br.x - n.x - gap - (d.x + g.x) * 0.5, br.y - d.y - gap - g.y), g),
		"left": Rect2(bl - Vector2(0.0, a.y), a),
		"right": Rect2(bl + Vector2(a.x + gap, -a.y), a),
		"stick_base": Rect2(bl + Vector2(margin, -margin - radius * 2.0), Vector2.ONE * radius * 2.0),
		"drift": Rect2(Vector2(br.x - n.x - gap - d.x, br.y - d.y), d),
		"brake": Rect2(Vector2(br.x - b.x, br.y - n.y - gap - b.y), b),
		"stick_zone": Rect2(Vector2(safe.position.x, safe.position.y + safe.size.y * STICK_ZONE_TOP),
			Vector2(safe.size.x * STICK_ZONE_WIDTH, safe.size.y * (1.0 - STICK_ZONE_TOP))),
		"stick_radius": radius}

func _place_ring() -> void:
	if ring == null or not rects.has("fire"):
		return
	var r: Rect2 = rects["fire"]
	ring.size = r.size * RING_GROW
	ring.position = r.get_center() - ring.size * 0.5
	ring.modulate.a = clampf(float(custom.get("opacity", 1.0)), 0.2, 1.0)

## The arrows and the stick stay where they are drawn: a thumb on an arrow may slide to the other one
## (or off it in a long bend) and keeps steering until it lifts; the stick's centre never moves.
func handle_event(event: InputEvent) -> bool:
	if event is InputEventScreenDrag and not edit_mode:
		var d := event as InputEventScreenDrag
		if ARROWS.has(str(_button_touch.get(d.index, ""))):
			var mid := ((rects["left"] as Rect2).get_center().x + (rects["right"] as Rect2).get_center().x) * 0.5
			var side := ARROWS[0] if d.position.x < mid else ARROWS[1]
			if side != _button_touch[d.index]:
				_button_touch[d.index] = side
				queue_redraw()
			return true
	return super.handle_event(event)

func _touch(index: int, pos: Vector2, pressed: bool) -> bool:
	if pressed and arrows() and not edit_mode:
		var had := _stick_index
		_stick_index = index  # taken: the parent then never opens a stick
		var hit := super._touch(index, pos, true)
		_stick_index = had
		return hit
	var new_stick := pressed and _stick_index == -1 and not edit_mode
	var used := super._touch(index, pos, pressed)
	if new_stick and _stick_index == index:
		_stick_center = (rects["stick_base"] as Rect2).get_center()
		_update_stick(pos)
	return used

## Hold the reset input for `ticks` (the HUD's Back to road button).
func ask_reset(ticks: int) -> void:
	_reset_ticks = ticks

func merge_into(f: InputFrame) -> void:
	if _reset_ticks > 0:
		_reset_ticks -= 1
		f.rear_modifier = true
	var stick := _stick_vec if _stick_index != -1 else Vector2.ZERO
	if stick != Vector2.ZERO and not tilt_steering:
		f.steer = signf(stick.x) * pow(absf(stick.x), STEER_CURVE)
	if arrows() and (is_pressed("left") or is_pressed("right")):
		f.steer = float(is_pressed("right")) - float(is_pressed("left"))
	var nitro := is_pressed("fire") or _fire_tapped
	_fire_tapped = false
	if is_pressed("brake"):
		f.throttle = -1.0
	elif stick.y < STICK_BRAKE_Y:
		f.throttle = stick.y
	elif auto_throttle and f.throttle >= 0.0:  # a held brake key or trigger still brakes
		if racing or nitro:
			f.throttle = 1.0
	elif stick != Vector2.ZERO or is_pressed("gas"):
		f.throttle = 1.0
	f.fire = f.fire or nitro
	f.drift = f.drift or is_pressed("drift")
	if steer_style == "auto" and copilot != null and racing and not tilt_steering:
		copilot.steer(f, f.steer)

func _draw() -> void:
	var opacity := clampf(float(custom.get("opacity", 1.0)), 0.2, 1.0)
	var font := get_theme_font("font", "RaceSmallLabel")
	for b: String in button_names():
		if not rects.has(b):
			continue
		var r: Rect2 = rects[b]
		var c := r.get_center()
		var rad := r.size.x * 0.5
		var fill: Color = FILL_PRESSED[b] if is_pressed(b) or (edit_mode and b == selected) else (FILL_NITRO if b == "fire" else FILL_IDLE)
		draw_circle(c, rad, Color(fill, fill.a * opacity), true, -1.0, true)
		if b != "fire":  # NITRO's rim is its tank gauge
			var rim: Color = RIM[b]
			draw_arc(c, rad, 0.0, TAU, 56, Color(rim, rim.a * opacity), maxf(2.0, rad * 0.045), true)
		if ARROWS.has(b):
			var u := rad * (0.42 if b == "right" else -0.42)
			draw_polyline(PackedVector2Array([c + Vector2(-u * 0.5, -rad * 0.42), c + Vector2(u * 0.6, 0), c + Vector2(-u * 0.5, rad * 0.42)]),
				Color(1, 1, 1, opacity), maxf(3.0, rad * 0.12), true)
			continue
		_icon(b, c + Vector2(0.0, -rad * 0.16), rad, Color(1, 1, 1, opacity))
		var label := button_label(b)
		var fs := int(maxf(10.0, r.size.x * 0.17))
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w * 0.5, rad * 0.58), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, opacity))
	var radius: float = rects.get("stick_radius", 64.0)
	if tilt_steering and _stick_index == -1 and rects.has("stick_zone"):
		var hfs := int(maxf(8.0, radius * TILT_HINT_SIZE))
		var hw := font.get_string_size(TILT_HINT, HORIZONTAL_ALIGNMENT_LEFT, -1, hfs).x
		draw_string(font, (rects["stick_zone"] as Rect2).get_center() + Vector2(-hw * 0.5, hfs * 0.35), TILT_HINT,
			HORIZONTAL_ALIGNMENT_LEFT, -1, hfs, Color(1, 1, 1, 0.5 * opacity))
	if not arrows() and not tilt_steering and rects.has("stick_base"):  # always there, thumb or not
		_stick_center = (rects["stick_base"] as Rect2).get_center()
		draw_arc(_stick_center, radius, 0.0, TAU, 56, Color(1, 1, 1, 0.3 * opacity), 2.0, true)
		draw_line(_stick_center - Vector2(radius, 0), _stick_center + Vector2(radius, 0), Color(1, 1, 1, 0.25 * opacity), 3.0, true)
		draw_circle(_stick_center + Vector2(_stick_vec.x, -_stick_vec.y) * radius, radius * 0.38, Color(1, 1, 1, 0.55 * opacity), true, -1.0, true)

## Icons drawn as strokes: a flame of two chevrons, an S of tyre tracks, two brake bars.
func _icon(b: String, c: Vector2, rad: float, col: Color) -> void:
	var w := maxf(2.0, rad * 2.0 * ICON_LINE)
	var u := rad * 0.3
	match b:
		"fire":
			for k in 3:
				var y := c.y + u * (0.55 * k - 0.35)
				draw_polyline(PackedVector2Array([Vector2(c.x - u, y + u * 0.6), Vector2(c.x, y), Vector2(c.x + u, y + u * 0.6)]),
					Color(col, col.a * (1.0 - 0.28 * k)), w, true)
		"drift":
			for side: float in [-0.35, 0.35]:
				var pts := PackedVector2Array()
				for i in 13:
					var t := i / 12.0
					pts.append(c + Vector2(sin(t * PI * 1.6 - 0.8) * u * 0.7 + side * u * 1.5, (t - 0.5) * u * 2.2))
				draw_polyline(pts, col, w, true)
		"gas":
			draw_polyline(PackedVector2Array([c + Vector2(-u, u * 0.5), c + Vector2(0, -u * 0.6), c + Vector2(u, u * 0.5)]), col, w * 1.4, true)
		"brake":
			for k in 2:
				draw_line(c + Vector2(-u * 0.9, (k - 0.5) * u), c + Vector2(u * 0.9, (k - 0.5) * u), col, w * 1.4, true)
