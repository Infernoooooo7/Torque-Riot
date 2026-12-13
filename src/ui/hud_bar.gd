class_name HudBar
extends Control
## A slim labelled bar for the HUD (health, shield, reload): chamfered like the theme's plates.

var value: float = 1.0:
	set(v):
		value = clampf(v, 0.0, 1.0)
		queue_redraw()
var fill: Color = Color(0.3, 0.9, 0.4)
var back: Color = Color(0, 0, 0, 0.45)
var caption: String = ""

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, back)
	draw_rect(Rect2(Vector2(2, 2), Vector2((size.x - 4.0) * value, size.y - 4.0)), fill)
	draw_rect(r, Color(1, 1, 1, 0.35), false, 1.5)
	if not caption.is_empty():
		var font := get_theme_default_font()
		var fs := int(size.y * 0.72)
		draw_string(font, Vector2(6, size.y * 0.5 + fs * 0.35), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(1, 1, 1, 0.95))
