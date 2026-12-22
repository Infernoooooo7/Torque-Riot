class_name RedlineGlyph
extends Control
## Small drawn pictures for the REDLINE menus: stars, level pips, tier badges and line icons.
## Vector, so they are sharp at any UI scale and need no image files.

const GOLD := Color("ffd166")
const RED := Color("ff3b4c")
const OFF := Color(1, 1, 1, 0.16)
const LINE := Color("f2f4f8")
const TIER_COLORS := {"D": Color("9aa3b2"), "C": Color("3ddc6a"), "B": Color("3aa0ff"), "A": Color("c06bff"), "S": Color("ffb020")}
const PIP_GAP := 4.0
const SLANT := 5.0

var kind: String = "star"  ## star | pips | tier | an icon name
var value: int = 0  ## pips lit / star lit (0 or 1) / nothing
var total: int = 5
var preview: int = 0  ## pips that would be added
var text: String = ""  ## tier letter
var tint: Color = LINE:
	set(v):
		tint = v
		queue_redraw()

static func make(parent: Node, p_kind: String, p_size: Vector2, p_value: int = 0) -> RedlineGlyph:
	var g := RedlineGlyph.new()
	g.kind = p_kind
	g.value = p_value
	g.custom_minimum_size = p_size
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(g)
	return g

static func tier(parent: Node, letter: String, p_size: Vector2 = Vector2(38, 30)) -> RedlineGlyph:
	var g := make(parent, "tier", p_size)
	g.text = letter
	return g

func set_value(v: int, p_preview: int = 0) -> void:
	value = v
	preview = p_preview
	queue_redraw()

func _draw() -> void:
	match kind:
		"star": _star(GOLD if value > 0 else OFF)
		"pips": _pips()
		"tier": _tier()
		_: _icon()

func _star(c: Color) -> void:
	var r := minf(size.x, size.y) * 0.5
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + TAU * i / 10.0
		pts.append(size * 0.5 + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, c)

func _pips() -> void:
	var w := (size.x - PIP_GAP * (total - 1) - SLANT) / total
	for i in total:
		var x := i * (w + PIP_GAP)
		var c := RED if i < value else (Color("3ddc6a") if i < value + preview else OFF)
		draw_colored_polygon(PackedVector2Array([Vector2(x + SLANT, 0), Vector2(x + w + SLANT, 0), Vector2(x + w, size.y), Vector2(x, size.y)]), c)

func _tier() -> void:
	var c: Color = TIER_COLORS.get(text, LINE)
	var s := size
	draw_colored_polygon(PackedVector2Array([Vector2(SLANT, 0), Vector2(s.x, 0), Vector2(s.x - SLANT, s.y), Vector2(0, s.y)]), c)
	var font := get_theme_font("font", "RlValueLabel")
	var fs := int(s.y * 0.78)
	draw_string(font, Vector2(0, s.y * 0.5 + fs * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, s.x, fs, Color("0e1118"))

## Icons are drawn on a 24 x 24 grid.
func _icon() -> void:
	var k := minf(size.x, size.y) / 24.0
	draw_set_transform((size - Vector2.ONE * 24.0 * k) * 0.5, 0.0, Vector2(k, k))
	var c := tint
	var w := 2.0
	match kind:
		"engine":
			draw_rect(Rect2(6, 9, 11, 9), c, false, w)
			draw_line(Vector2(9, 9), Vector2(9, 5), c, w)
			draw_line(Vector2(14, 9), Vector2(14, 5), c, w)
			draw_line(Vector2(7, 5), Vector2(16, 5), c, w)
			draw_line(Vector2(2, 13), Vector2(6, 13), c, w)
			draw_line(Vector2(2, 10), Vector2(2, 16), c, w)
			draw_line(Vector2(17, 13), Vector2(22, 13), c, w)
		"turbo":
			draw_arc(Vector2(11, 13), 8.0, 0.0, TAU, 28, c, w, true)
			draw_circle(Vector2(11, 13), 2.0, c)
			for i in 6:
				var a := TAU * i / 6.0
				draw_line(Vector2(11, 13) + Vector2.from_angle(a) * 2.5, Vector2(11, 13) + Vector2.from_angle(a + 0.6) * 6.5, c, 1.6, true)
			draw_line(Vector2(11, 5), Vector2(22, 5), c, w)
			draw_line(Vector2(19, 13), Vector2(22, 10), c, w)
		"gearbox":
			for x: float in [5.0, 12.0, 19.0]:
				draw_line(Vector2(x, 6), Vector2(x, 18 if x < 19.0 else 12), c, w)
				draw_circle(Vector2(x, 5), 2.2, c)
			draw_circle(Vector2(5, 19), 2.2, c)
			draw_circle(Vector2(12, 19), 2.2, c)
			draw_line(Vector2(5, 12), Vector2(20, 12), c, w)
		"tyres":
			draw_arc(Vector2(12, 12), 9.5, 0.0, TAU, 32, c, 3.0, true)
			draw_arc(Vector2(12, 12), 5.0, 0.0, TAU, 24, c, 1.6, true)
			for i in 5:
				draw_line(Vector2(12, 12), Vector2(12, 12) + Vector2.from_angle(TAU * i / 5.0 - PI / 2.0) * 5.0, c, 1.6, true)
		"brakes":
			draw_arc(Vector2(11, 13), 8.0, 0.0, TAU, 28, c, w, true)
			draw_arc(Vector2(11, 13), 2.5, 0.0, TAU, 16, c, w, true)
			draw_arc(Vector2(11, 13), 9.5, -1.3, 0.2, 12, RED if tint == LINE else c, 5.0)
		"aero":
			draw_line(Vector2(3, 7), Vector2(21, 7), c, 3.0)
			draw_line(Vector2(3, 4), Vector2(3, 11), c, w)
			draw_line(Vector2(21, 4), Vector2(21, 11), c, w)
			draw_line(Vector2(8, 8), Vector2(9, 17), c, w)
			draw_line(Vector2(16, 8), Vector2(15, 17), c, w)
			draw_line(Vector2(4, 18), Vector2(20, 18), c, w)
		"nitro":
			draw_rect(Rect2(8, 8, 8, 13), c, false, w)
			draw_rect(Rect2(10, 4, 4, 4), c, true)
			draw_colored_polygon(PackedVector2Array([Vector2(13, 10), Vector2(9.8, 15), Vector2(12, 15), Vector2(11, 19), Vector2(14.4, 13.6), Vector2(12.2, 13.6)]), c)
		"weight":
			draw_arc(Vector2(12, 6), 2.6, 0.0, TAU, 16, c, w, true)
			draw_polyline(PackedVector2Array([Vector2(8, 9), Vector2(16, 9), Vector2(20, 20), Vector2(4, 20), Vector2(8, 9)]), c, w, true)
			draw_line(Vector2(12, 12), Vector2(12, 17), c, w)
			draw_polyline(PackedVector2Array([Vector2(9.8, 15), Vector2(12, 17.4), Vector2(14.2, 15)]), c, w)
		"credits":
			draw_circle(Vector2(12, 12), 10.0, GOLD)
			draw_arc(Vector2(12, 12), 7.2, 0.0, TAU, 28, Color("6b4a00"), 1.6, true)
			draw_colored_polygon(PackedVector2Array([Vector2(13.6, 6.6), Vector2(8.8, 13), Vector2(11.6, 13), Vector2(10.4, 17.6), Vector2(15.2, 11), Vector2(12.4, 11)]), Color("6b4a00"))
		"lock":
			draw_rect(Rect2(5, 11, 14, 10), c, true)
			draw_arc(Vector2(12, 11), 4.5, PI, TAU, 14, c, w, true)
		"gear":
			draw_arc(Vector2(12, 12), 6.6, 0.0, TAU, 28, c, 2.6, true)
			draw_arc(Vector2(12, 12), 2.4, 0.0, TAU, 16, c, w, true)
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0)
				draw_line(Vector2(12, 12) + d * 7.0, Vector2(12, 12) + d * 10.6, c, 3.6, true)
		"exit":
			draw_polyline(PackedVector2Array([Vector2(14, 4), Vector2(5, 4), Vector2(5, 20), Vector2(14, 20)]), c, w)
			draw_line(Vector2(10, 12), Vector2(21, 12), c, w)
			draw_polyline(PackedVector2Array([Vector2(17, 8), Vector2(21, 12), Vector2(17, 16)]), c, w)
		"key":
			draw_arc(Vector2(7.5, 12), 4.2, 0.0, TAU, 20, c, w, true)
			draw_line(Vector2(11.7, 12), Vector2(21, 12), c, w)
			draw_line(Vector2(20, 12), Vector2(20, 16), c, w)
			draw_line(Vector2(16.4, 12), Vector2(16.4, 15), c, w)
		"check":
			draw_polyline(PackedVector2Array([Vector2(4, 13), Vector2(10, 19), Vector2(20, 6)]), c, 3.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
