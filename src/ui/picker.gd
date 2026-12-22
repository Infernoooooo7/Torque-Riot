class_name Picker
extends HBoxContainer
## One choice with two thumb-sized arrows, and a picture of what is chosen when there is one. Stands in
## for a drop-down list in the game menus (same calls: item_count, get_item_text, select, item_selected).

signal item_selected(index: int)

const ARROW := 48.0
const PICTURE_H := 108.0
const PLAIN_H := 58.0

var items: Array = []
var pictures: Array = []  ## one Texture2D per item, or empty
var selected: int = 0
var item_count: int:
	get: return items.size()
var _value: Label
var _face: Control

static func make(parent: Node, node_name: String, caption: String, names: Array, index: int, on_pick: Callable, pics: Array = []) -> Picker:
	var p := Picker.new()
	p.name = node_name
	p.items = names
	p.pictures = pics
	p.selected = clampi(index, 0, maxi(0, names.size() - 1))
	p.theme_type_variation = "RlRow"
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size.y = PLAIN_H if pics.is_empty() else PICTURE_H
	p._build(caption)
	p.item_selected.connect(on_pick)
	parent.add_child(p)
	return p

func _build(caption: String) -> void:
	_arrow("‹", "Prev", -1)
	_face = Control.new()
	_face.name = "Face"
	_face.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.clip_contents = true
	_face.draw.connect(_paint)
	add_child(_face)
	var col := RedlineTab.column(_face, true)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER if pictures.is_empty() else BoxContainer.ALIGNMENT_END
	for part: Array in [[caption, "MenuTileSmallLabel" if not pictures.is_empty() else "MenuDimLabel", "Caption"],
			["", "MenuTileLabel" if not pictures.is_empty() else "MenuValueLabel", "Value"]]:
		var l := RedlineTab.text(col, part[0], part[1], part[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		_value = l
	_arrow("›", "Next", 1)
	select(selected)

func _arrow(t: String, id: String, by: int) -> void:
	var b := RedlineTab.button(self, t, id, step.bind(by), "MenuArrowButton", Vector2(ARROW, ARROW))
	b.size_flags_vertical = Control.SIZE_FILL

func step(by: int) -> void:
	if items.is_empty():
		return
	Audio.play_ui("ui_tick")
	select(posmod(selected + by, items.size()))
	item_selected.emit(selected)

func select(index: int) -> void:
	selected = index
	_value.text = str(items[index]) if index < items.size() else ""
	_face.queue_redraw()

func get_item_text(index: int) -> String:
	return str(items[index])

func _paint() -> void:
	if pictures.is_empty():
		return
	var s := _face.size
	var box := Rect2(Vector2.ZERO, s)
	var shape := PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)])
	MenuArt.draw(_face, pictures[selected] as Texture2D, shape, box, Color.WHITE)
	var clear := Color(0.03, 0.04, 0.06, 0.0)
	var dark := Color(0.03, 0.04, 0.06, 0.85)
	var y := s.y * 0.35
	_face.draw_polygon(PackedVector2Array([Vector2(0, y), Vector2(s.x, y), s, Vector2(0, s.y)]), PackedColorArray([clear, clear, dark, dark]))
