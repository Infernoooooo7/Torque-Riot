class_name Screen
extends Control
## Base for full-screen menus (docs/UI_STYLE.md): backdrop, content inside the display safe area,
## header with Back + title, 200 ms slide-and-fade in (fade only with Reduced motion), gamepad focus
## chain and interaction sounds. Subclasses override build(); `overlay` screens (opened on top of a
## match) close themselves on Back instead of changing scene.

signal closed

const MENU := "res://src/ui/main_menu.tscn"
const ENTER_S := 0.2  ## UI_STYLE motion: 150–250 ms ease-out
const SLIDE_PX := 16.0
const MARGIN := 24.0

var title_text: String = ""
var back_target: String = ""  ## scene Back goes to ("" and not overlay = no Back button)
var overlay: bool = false
var see_through: bool = false  ## dim scrim instead of the solid backdrop (title over the 3D yard)
var header: HBoxContainer
var body: VBoxContainer
var back_button: Button
var frame: Control

## Open screens, oldest first: only the newest one answers Back (one gesture = one screen).
static var _open: Array[Screen] = []

static func top() -> Screen:
	for i in range(_open.size() - 1, -1, -1):
		if is_instance_valid(_open[i]) and _open[i].is_inside_tree() and _open[i].is_visible_in_tree():
			return _open[i]
	return null

func _enter_tree() -> void:
	_open.append(self)

func _exit_tree() -> void:
	_open.erase(self)

const ENTER_TIME := ENTER_S  ## s the content glides in (tests read this)
var music: bool = true  ## menu screens play the menu music (overlays leave the audio alone)

func _ready() -> void:
	if overlay:
		process_mode = Node.PROCESS_MODE_ALWAYS  # usable over a paused practice match
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := Panel.new()
	bg.name = "Backdrop"
	bg.theme_type_variation = "Scrim" if (overlay or see_through) else "Backdrop"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	frame = Control.new()
	frame.name = "Frame"
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(frame)
	var col := VBoxContainer.new()
	col.name = "Column"
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_child(col)
	header = HBoxContainer.new()
	header.name = "Header"
	col.add_child(header)
	if overlay or not back_target.is_empty():
		back_button = Button.new()
		back_button.name = "Back"
		back_button.text = "‹ Back"
		back_button.custom_minimum_size = Vector2(160, 64)
		back_button.pressed.connect(go_back)
		header.add_child(back_button)
	if not title_text.is_empty():
		var t := Label.new()
		t.name = "Title"
		t.text = title_text
		t.theme_type_variation = "HeaderLabel"
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		header.add_child(t)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	body = VBoxContainer.new()
	body.name = "Body"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	build()
	_fit_safe_area()
	get_viewport().size_changed.connect(_fit_safe_area)
	refocus()
	_enter()

## Subclasses add their content to `body` (and `header` if needed).
func build() -> void:
	pass

func _fit_safe_area() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport_rect().size
	var safe := TouchControls.safe_rect(vp)
	frame.offset_left = safe.position.x + MARGIN
	frame.offset_top = safe.position.y + MARGIN
	frame.offset_right = -(vp.x - safe.end.x) - MARGIN
	frame.offset_bottom = -(vp.y - safe.end.y) - MARGIN

## Re-chain focus after content changes; focus the first control (or `first`).
func refocus(first: Control = null) -> void:
	var list := UiKit.auto_focus(self)
	var target: Control = first
	if target == null:
		# First control that isn't Back or a text field (focusing a LineEdit pops the phone keyboard).
		for c: Control in list:
			if c != back_button and not c is LineEdit:
				target = c
				break
	if target == null and not list.is_empty():
		target = list[0]
	if target != null and is_inside_tree():
		_focus_later.call_deferred(target)

func _focus_later(c: Control) -> void:
	if is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree():
		c.grab_focus()

func _enter() -> void:
	if not overlay and music:
		Audio.menu_music(true)
	# Screens over a live 3D scene (menu, title) fade only their content, so the scene stays put.
	var target: CanvasItem = frame.get_node("Column") as Control if see_through else self
	target.modulate.a = 0.0
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).set_parallel()
	tw.tween_property(target, "modulate:a", 1.0, ENTER_S)
	if not Prefs.reduced_motion():
		frame.position.y += SLIDE_PX
		tw.tween_property(frame, "position:y", frame.position.y - SLIDE_PX, ENTER_S)

func go_back() -> void:
	Audio.play_ui("ui_back")
	if overlay:
		closed.emit()
		queue_free()
	else:
		UiKit.go(self, back_target if not back_target.is_empty() else MENU)

## Android back gesture / button.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and can_go_back():
		go_back()

func can_go_back() -> bool:
	return back_button != null and back_button.visible and is_visible_in_tree() and top() == self

func _unhandled_input(event: InputEvent) -> void:
	if (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")) and can_go_back():
		get_viewport().set_input_as_handled()
		go_back()
