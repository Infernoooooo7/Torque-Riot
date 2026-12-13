class_name UiKit
extends RefCounted
## Tiny helpers for the placeholder menus (M2). Real styling arrives with ui/theme.tres in M6.

const BUTTON_MIN := Vector2(360, 72)

## Last navigation target requested by a screen (tests read this).
static var last_navigation: String = ""

## Change to another screen. Only swaps scenes when `from` is the running scene, so screens can be
## instantiated inside tests without tearing the test runner down.
static func go(from: Node, scene_path: String) -> void:
	last_navigation = scene_path
	var tree := from.get_tree()
	if tree != null and tree.current_scene == from:
		tree.change_scene_to_file.call_deferred(scene_path)

static func vbox(parent: Control, gap: int = 16) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	parent.add_child(v)
	return v

static func button(parent: Control, text: String, on_press: Callable, node_name: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = BUTTON_MIN
	if not node_name.is_empty():
		b.name = node_name
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b

static func label(parent: Control, text: String, node_name: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(BUTTON_MIN.x * 1.6, 0)
	if not node_name.is_empty():
		l.name = node_name
	parent.add_child(l)
	return l

static func centered_root(owner: Control) -> VBoxContainer:
	owner.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.078, 0.086, 0.11)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	owner.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	owner.add_child(center)
	return vbox(center)

## Link focus neighbours top-to-bottom for gamepad navigation.
static func chain_focus(controls: Array) -> void:
	for i in controls.size():
		var c: Control = controls[i]
		c.focus_neighbor_top = c.get_path_to(controls[(i - 1 + controls.size()) % controls.size()])
		c.focus_neighbor_bottom = c.get_path_to(controls[(i + 1) % controls.size()])
