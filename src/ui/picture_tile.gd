class_name PictureTile
extends Button
## A big button that is a picture: photo, dark foot, name and one line under it. The frame comes from
## the theme (MenuTileButton orange, RlTileButton red).

const CUT := 12.0
const SHADE := 0.62  ## share of the height the dark foot covers
const DIM := Color(0.62, 0.64, 0.7)  ## tiles that aren't chosen step back a little

var picture: Texture2D:
	set(v):
		picture = v
		queue_redraw()
var title: Label
var note: Label
var dim_unless_pressed: bool = false

static func make(parent: Node, node_name: String, name_text: String, note_text: String, tex: Texture2D, on_press: Callable,
		variation: String = "MenuTileButton") -> PictureTile:
	var b := PictureTile.new()
	b.name = node_name
	b.theme_type_variation = variation
	b.picture = tex
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.pressed.connect(on_press)
	var col := RedlineTab.inside(b, true)
	col.alignment = BoxContainer.ALIGNMENT_END
	b.title = RedlineTab.text(col, name_text, "MenuTileLabel")
	b.note = RedlineTab.text(col, note_text, "MenuTileSmallLabel")
	b.note.visible = not note_text.is_empty()
	for l: Label in [b.title, b.note]:  # a narrow tile takes a second line rather than cut a word
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(b)
	return b

func _ready() -> void:
	for s: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited, button_down, button_up, resized]:
		s.connect(queue_redraw)
	toggled.connect(func(_on: bool) -> void: queue_redraw())

func _draw() -> void:
	var w := size.x
	var h := size.y
	var shape := PackedVector2Array([Vector2(CUT, 0), Vector2(w, 0), Vector2(w, h - CUT), Vector2(w - CUT, h), Vector2(0, h), Vector2(0, CUT)])
	var lit := button_pressed or not dim_unless_pressed or has_focus()
	MenuArt.draw(self, picture, shape, Rect2(Vector2.ZERO, size), Color.WHITE if lit else DIM, 1.05 if is_pressed() else 1.0)
	var y := h * (1.0 - SHADE)
	var clear := Color(0.03, 0.04, 0.06, 0.0)
	var dark := Color(0.03, 0.04, 0.06, 0.88)
	draw_polygon(PackedVector2Array([Vector2(0, y), Vector2(w, y), Vector2(w, h - CUT), Vector2(w - CUT, h), Vector2(0, h)]),
		PackedColorArray([clear, clear, dark, dark, dark]))
	var state := "pressed" if button_pressed else ("hover" if is_hovered() else "normal")
	draw_style_box(get_theme_stylebox(state), Rect2(Vector2.ZERO, size))
	if has_focus():
		draw_style_box(get_theme_stylebox("focus"), Rect2(Vector2.ZERO, size))
