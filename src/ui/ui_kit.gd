class_name UiKit
extends RefCounted
## Small builders shared by the screens. All styling comes from res://ui/theme.tres (type
## variations), never per-control overrides (tests/unit/test_ui_rules.gd).

const BUTTON_MIN := Vector2(360, 72)
const ROW_MIN_H := 56.0  ## ≥ 48 dp touch target plus breathing room

## Last navigation target requested by a screen (tests read this).
static var last_navigation: String = ""

## Change to another screen. Only swaps scenes when `from` is the running scene, so screens can be
## instantiated inside tests without tearing the test runner down.
static func go(from: Node, scene_path: String) -> void:
	last_navigation = scene_path
	var tree := from.get_tree()
	if tree != null and tree.current_scene == from:
		if from is Screen and (from as Screen).is_home:
			Screen.home = from.scene_file_path
		Transition.go(scene_path)  # fade through dark (owner: smooth, silky transitions)

static func vbox(parent: Control, _gap: int = 0) -> VBoxContainer:
	var v := VBoxContainer.new()
	parent.add_child(v)
	return v

static func hbox(parent: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	parent.add_child(h)
	return h

static func button(parent: Control, text: String, on_press: Callable, node_name: String = "",
		variation: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = BUTTON_MIN
	b.theme_type_variation = variation
	if not node_name.is_empty():
		b.name = node_name
	b.pressed.connect(func() -> void: Audio.play_ui("ui_confirm"))
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b

const ICON_BUTTON := Vector2(64, 56)
const ICON_SIZE := Vector2(30, 30)

## A small square button with a drawn icon (gear, exit, key).
static func icon_button(parent: Control, icon: String, node_name: String, on_press: Callable, variation: String = "MenuButton2") -> Button:
	var b := button(parent, "", on_press, node_name, variation)
	b.custom_minimum_size = ICON_BUTTON
	b.tooltip_text = node_name
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.add_child(c)
	RedlineGlyph.make(c, icon, ICON_SIZE)
	return b

static func label(parent: Control, text: String, node_name: String = "", variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(BUTTON_MIN.x * 1.6, 0)
	l.theme_type_variation = variation
	if not node_name.is_empty():
		l.name = node_name
	parent.add_child(l)
	return l

const RAIL_W := 230.0
const RAIL_BUTTON_H := 60.0

## A titled card that holds related rows. Returns its column.
static func group(parent: Control, title: String, node_name: String = "") -> VBoxContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "MenuGroupPanel"
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not node_name.is_empty():
		p.name = node_name
	parent.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	if not title.is_empty():
		var l := Label.new()
		l.text = title
		l.theme_type_variation = "MenuGroupLabel"
		v.add_child(l)
	return v

## Text that fills its card and wraps (label() keeps a fixed minimum width).
static func note(parent: Control, text: String, node_name: String = "") -> Label:
	var l := label(parent, text, node_name, "MenuDimLabel")
	l.custom_minimum_size.x = 0
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

## Cards side by side.
static func columns(parent: Control, node_name: String = "Columns") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = node_name
	h.theme_type_variation = "MenuColumnsRow"
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(h)
	return h

## A row under the scrolling page that is always in view: where a screen's main button lives.
static func footer(s: Screen) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = "Footer"
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	s.header.get_parent().add_child(h)
	return h

## Turns a screen into "pages on the left, content on the right": the rail stays put while the content
## scrolls. Returns the rail; the screen's `body` keeps being the scrolling content.
static func rail(s: Screen) -> VBoxContainer:
	var scroll := s.body.get_parent() as ScrollContainer
	var col := scroll.get_parent()
	var h := HBoxContainer.new()
	h.name = "Pages"
	h.theme_type_variation = "MenuPagesRow"
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(h)
	var r := VBoxContainer.new()
	r.name = "Tabs"
	r.custom_minimum_size.x = RAIL_W
	h.add_child(r)
	scroll.reparent(h, false)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r

static func rail_button(rail_box: Control, text: String, node_name: String, on_press: Callable) -> Button:
	var b := button(rail_box, text, on_press, node_name, "MenuRailButton")
	b.toggle_mode = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(RAIL_W, RAIL_BUTTON_H)
	return b

## "Label ........ [control]" settings row.
static func row(parent: Control, text: String, control: Control, node_name: String = "") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(0, ROW_MIN_H)
	if not node_name.is_empty():
		h.name = node_name
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	control.custom_minimum_size.x = maxf(control.custom_minimum_size.x, 320.0)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(control)
	parent.add_child(h)
	return h

static func slider(min_v: float, max_v: float, step: float, value: float, on_change: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(320, 48)
	s.value_changed.connect(func(_v: float) -> void: Audio.play_ui("ui_tick"))
	s.value_changed.connect(on_change)
	return s

static func check(value: bool, on_toggle: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.button_pressed = value
	c.custom_minimum_size = Vector2(96, 56)
	c.toggled.connect(func(_v: bool) -> void: Audio.play_ui("ui_tick"))
	c.toggled.connect(on_toggle)
	return c

static func options(items: Variant, selected: int, on_select: Callable) -> OptionButton:  # Array or PackedStringArray
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it))
	o.select(clampi(selected, 0, o.item_count - 1))
	o.custom_minimum_size = Vector2(320, 56)
	o.item_selected.connect(func(_i: int) -> void: Audio.play_ui("ui_tick"))
	o.item_selected.connect(on_select)
	return o

static func centered_root(owner: Control) -> VBoxContainer:
	owner.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := Panel.new()
	bg.theme_type_variation = "Backdrop"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	owner.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	owner.add_child(center)
	return vbox(center)

## Link focus neighbours top-to-bottom for gamepad navigation.
static func chain_focus(controls: Array) -> void:
	var n := controls.size()
	for i in n:
		var c: Control = controls[i]
		var prev: Control = controls[(i - 1 + n) % n]
		var next: Control = controls[(i + 1) % n]
		c.focus_neighbor_top = c.get_path_to(prev)
		c.focus_neighbor_bottom = c.get_path_to(next)
		c.focus_neighbor_left = c.get_path_to(prev)
		c.focus_neighbor_right = c.get_path_to(next)
		c.focus_previous = c.get_path_to(prev)
		c.focus_next = c.get_path_to(next)

## Every visible, focusable control under `root`, in tree order.
static func focusables(root: Node) -> Array:
	var out: Array = []
	for n in root.find_children("*", "Control", true, false):
		var c := n as Control
		if c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree():
			out.append(c)
	return out

## Chain every visible focusable control under `root` and give each a focus sound.
static func auto_focus(root: Node) -> Array:
	var list := focusables(root)
	if list.is_empty():
		return list
	chain_focus(list)
	for c: Control in list:
		if not c.has_meta("ui_sound"):
			c.set_meta("ui_sound", true)
			c.focus_entered.connect(func() -> void: Audio.play_ui("ui_tick"))
	return list
