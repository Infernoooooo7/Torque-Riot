class_name RedlineTab
extends Control
## One page of the REDLINE hub: panels laid over the showroom, which stays visible and draggable
## between them. Subclasses fill build() and update themselves in refresh().

const GAP := 12
const ROW_H := 56.0

var hub: RedlineHub

## Pages: anchors of something already on the page need keep_offsets = true. Without it Godot moves the offsets to keep the
## old place, minus the page's whole width, except on the first page shown, which has no size yet (2.0.2's squashed home).
func setup(p_hub: RedlineHub) -> void:
	hub = p_hub
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func build() -> void:
	pass

func refresh() -> void:
	pass

## Where the cursor starts; null = the page's first control.
func first_focus() -> Control:
	return null

## Camera for this page: [yaw, pitch, distance, shift].
func view() -> Array:
	return [NAN, 10.0, 8.6, Vector2.ZERO]

## A glass panel at the left or right edge, full height, `width` wide. Returns its column.
func side_panel(width: float, right: bool = false, node_name: String = "") -> VBoxContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "RlGlassPanel"
	p.name = node_name if not node_name.is_empty() else ("Right" if right else "Left")
	p.set_anchors_preset(Control.PRESET_RIGHT_WIDE if right else Control.PRESET_LEFT_WIDE)
	if right:
		p.offset_left = -width
		p.offset_right = 0.0
	else:
		p.offset_right = width
	add_child(p)
	return column(p)

## A side panel whose content scrolls when there is no room for it (forms above the phone's keyboard).
func scroll_panel(width: float, node_name: String) -> VBoxContainer:
	var p := side_panel(width, false, node_name).get_parent() as PanelContainer
	var v := p.get_child(0) as VBoxContainer
	p.remove_child(v)
	var s := ScrollContainer.new()
	s.name = "FormScroll"
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.follow_focus = true
	p.add_child(s)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.add_child(v)
	return v

static func column(parent: Node, tight: bool = false) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.theme_type_variation = "RlTightColumn" if tight else "RlColumn"
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(v)
	return v

static func text(parent: Node, t: String, variation: String, node_name: String = "", wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = t
	l.theme_type_variation = variation
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not node_name.is_empty():
		l.name = node_name
	parent.add_child(l)
	return l

static func row(parent: Node, node_name: String = "") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.theme_type_variation = "RlRow"
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not node_name.is_empty():
		h.name = node_name
	parent.add_child(h)
	return h

static func spacer(parent: Node) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(c)
	return c

static func button(parent: Node, t: String, node_name: String, on_press: Callable, variation: String = "RlButton",
		min_size: Vector2 = Vector2(0, ROW_H)) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = t
	b.theme_type_variation = variation
	b.custom_minimum_size = min_size
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b

## "Label  ‹ value ›": a choice made with two thumb-sized arrows. `items` = names; calls back with
## the new index.
static func stepper(parent: Node, label: String, node_name: String, items: Array, index: int, on_change: Callable) -> HBoxContainer:
	var h := row(parent, node_name)
	h.set_meta("index", index)
	text(h, label, "RlTextLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value := Label.new()
	var move := func(by: int) -> void:
		var i := posmod(int(h.get_meta("index")) + by, items.size())
		h.set_meta("index", i)
		value.text = str(items[i])
		Audio.play_ui("ui_tick")
		on_change.call(i)
	button(h, "‹", "Prev", move.bind(-1), "RlArrowButton", Vector2(ROW_H, ROW_H))
	value.name = "Value"
	value.text = str(items[index])
	value.theme_type_variation = "RlValueLabel"
	value.custom_minimum_size.x = 190
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.clip_text = true
	h.add_child(value)
	button(h, "›", "Next", move.bind(1), "RlArrowButton", Vector2(ROW_H, ROW_H))
	return h

## An on/off button: red with a tick while on.
static func toggle(parent: Node, label: String, node_name: String, on: bool, on_change: Callable) -> Button:
	var b := button(parent, "", node_name, func() -> void: pass, "RlCardButton", Vector2(190, 50))
	b.toggle_mode = true
	b.set_pressed_no_signal(on)
	var h := inside(b)
	var g := RedlineGlyph.make(h, "check", Vector2(22, 22))
	g.modulate.a = 1.0 if on else 0.15
	text(h, label, "RlTextLabel")
	b.toggled.connect(func(v: bool) -> void:
		Audio.play_ui("ui_tick")
		g.modulate.a = 1.0 if v else 0.15
		on_change.call(v))
	return b

## A toggle card with its own content on top of the button. Returns [button, content row].
static func card(parent: Node, node_name: String, min_size: Vector2, pressed: bool, on_press: Callable) -> Button:
	var b := button(parent, "", node_name, on_press, "RlCardButton", min_size)
	b.toggle_mode = true
	b.set_pressed_no_signal(pressed)
	return b

static func inside(b: Button, vertical: bool = false) -> BoxContainer:
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.offset_left = 14
	m.offset_right = -12
	m.offset_top = 6
	m.offset_bottom = -6
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	if vertical:
		var v := column(m, true)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		return v
	return row(m)
