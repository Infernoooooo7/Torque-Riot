class_name RadarSweep
extends Control
## A small radar that turns while the game is looking for something (2.2): games on the Wi-Fi page,
## drivers before a match. Reduced motion: the rings and dots only.

const TURN := 4.6  ## rad/s
const TAIL := 26

var accent: Color = Color("ff8a1f")
var _age: float = 0.0

static func make(parent: Node, side: float, tone: Color) -> RadarSweep:
	var r := RadarSweep.new()
	r.name = "Radar"
	r.accent = tone
	r.custom_minimum_size = Vector2(side, side)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

func _process(delta: float) -> void:
	if is_visible_in_tree() and not Prefs.reduced_motion():
		_age += delta
		queue_redraw()

func _draw() -> void:
	paint(self, size * 0.5, minf(size.x, size.y) * 0.42, _age, accent)

static func paint(on: CanvasItem, c: Vector2, r: float, age: float, accent: Color) -> void:
	for i in 3:
		on.draw_arc(c, r * (i + 1) / 3.0, 0, TAU, 48, Color(1, 1, 1, 0.14), 1.5, true)
	var ping := fposmod(age, 1.1) / 1.1
	on.draw_arc(c, r * (0.2 + ping), 0, TAU, 48, Color(accent, 0.6 * (1.0 - ping)), r / 30.0, true)
	var a := age * TURN
	var fan := PackedVector2Array([c])  # the beam and its fading tail, one polygon
	var tones := PackedColorArray([Color(accent, 0.5)])
	for i in TAIL:
		fan.append(c + Vector2.from_angle(a - i * 0.045) * r)
		tones.append(Color(accent, 0.65 * (1.0 - float(i) / TAIL)))
	on.draw_polygon(fan, tones)
	for i in 6:  # what it has passed over lights up
		var at := i * 2.399 + 0.6
		var since := fposmod(a - at, TAU) / TURN
		var p := c + Vector2.from_angle(at) * r * (0.35 + 0.6 * fposmod(i * 0.618, 1.0))
		on.draw_circle(p, maxf(2.0, r / 20.0), Color(1, 1, 1, 0.12 + 0.88 * exp(-since * 2.4)), true, -1.0, true)
