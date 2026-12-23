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
const TIGHT := 8.0  ## margin above the header and under the page while the phone's keyboard is open

var title_text: String = ""
var back_target: String = ""  ## scene Back goes to ("" and not overlay = no Back button)
const LAUNCH := "res://src/ui/launch.tscn"  ## RIOT or REDLINE?
var is_home: bool = false  ## a game's home (or the launch screen): Back from a shared page returns here
const REDLINE_HOME := "res://src/redline/ui/hub.tscn"
const SCENERY_TINT := Color(1, 1, 1, 0.16)
static var home: String = MENU  ## the home the player came from
var overlay: bool = false
var see_through: bool = false  ## dim scrim instead of the solid backdrop (title over the 3D yard)
var header: HBoxContainer
var body: VBoxContainer
var back_button: Button
var frame: Control
var done_button: Button  ## beside the title while typing: closes the keyboard
var _keyboard: float = 0.0  ## height of the phone's keyboard in UI units (0 = closed)

static var test_keyboard_height: float = -1.0  ## tests pretend a keyboard of this height is open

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
	if not overlay and not see_through:
		_scenery()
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
		back_button.theme_type_variation = "MenuButton2"
		back_button.custom_minimum_size = Vector2(130, 56)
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
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	body = VBoxContainer.new()
	body.name = "Body"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	build()
	done_button = Button.new()
	done_button.name = "DoneTyping"
	done_button.text = "Done"
	done_button.theme_type_variation = "PrimaryButton"
	done_button.custom_minimum_size = Vector2(120, 56)
	done_button.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	done_button.visible = false
	done_button.pressed.connect(stop_typing)
	header.add_child(done_button)
	gui_input.connect(_on_empty_tap)
	get_tree().process_frame.connect(_watch_keyboard)
	_fit_safe_area()
	get_viewport().size_changed.connect(_fit_safe_area)
	refocus()
	_enter()

## A photo from the game you came from, dimmed far down: pages are not empty black boxes.
func _scenery() -> void:
	var tex := MenuArt.pic("launch_redline" if home == REDLINE_HOME else "launch_riot")
	if tex == null:
		return
	var r := TextureRect.new()
	r.name = "Scenery"
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.modulate = SCENERY_TINT
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(r)

## Subclasses add their content to `body` (and `header` if needed).
func build() -> void:
	pass

func _fit_safe_area() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport_rect().size
	var safe := TouchControls.safe_rect(vp)
	frame.offset_left = safe.position.x + MARGIN
	frame.offset_top = safe.position.y + (TIGHT if _keyboard > 0.0 else MARGIN) + _slide
	frame.offset_right = -(vp.x - safe.end.x) - MARGIN
	frame.offset_bottom = (-(_keyboard + TIGHT) if _keyboard > 0.0 else -(vp.y - safe.end.y) - MARGIN) + _slide

# ---------------------------------------------------------------- the phone's keyboard

## Height of the on-screen keyboard in UI units, 0 while it is closed.
static func keyboard_height(view: Vector2) -> float:
	if test_keyboard_height >= 0.0:
		return test_keyboard_height
	if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		return 0.0
	return DisplayServer.virtual_keyboard_get_height() * view.y / maxf(1.0, DisplayServer.window_get_size().y)

## While the keyboard is open the whole screen lives above it: the header (and Back) stays, the page
## shrinks and scrolls to the field being typed in. The page never slides over the header.
func _watch_keyboard() -> void:
	if not is_visible_in_tree():
		return
	var h := keyboard_height(get_viewport_rect().size)
	if is_equal_approx(h, _keyboard):
		return
	_keyboard = h
	done_button.visible = h > 0.0
	keyboard_changed(h > 0.0)
	_fit_safe_area()
	_show_field.call_deferred()

## For pages with their own layout: make room when the keyboard opens.
func keyboard_changed(_open_now: bool) -> void:
	pass

func _show_field() -> void:
	for i in 2:  # the shrunken page needs a frame to lay itself out, and one more to scroll
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree() or not typing():
		return
	var field := get_viewport().gui_get_focus_owner()
	var n: Node = field
	while n != null and n != self:
		if n is ScrollContainer:
			(n as ScrollContainer).ensure_control_visible(field)
		n = n.get_parent()

func typing() -> bool:
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return _keyboard > 0.0 and (f is LineEdit or f is TextEdit)

func stop_typing() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f != null:
		f.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()

## A tap beside the fields closes the keyboard, as in every phone app.
func _on_empty_tap(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_pressed() and typing():
		stop_typing()

## Re-chain focus after content changes; focus the first control (or `first`).
## Where the cursor starts on this page; null = its first control.
func first_focus() -> Control:
	return null

func refocus(first: Control = null) -> void:
	var list := UiKit.auto_focus(self)
	var target: Control = first if first != null else first_focus()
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
		Audio.menu_music(true, "menu_redline" if home == REDLINE_HOME else "menu_riot")
	# Screens over a live 3D scene (menu, title) fade only their content, so the scene stays put.
	var target: CanvasItem = frame.get_node("Column") as Control if see_through else self
	target.modulate.a = 0.0
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).set_parallel()
	tw.tween_property(target, "modulate:a", 1.0, ENTER_S)
	if not Prefs.reduced_motion():
		tw.tween_method(_slide_to, SLIDE_PX, 0.0, ENTER_S)
		_slide_to(SLIDE_PX)
		UiMotion.arrive.call_deferred(frame)

var _slide: float = 0.0  ## entering: how far below its place the page still is

func _slide_to(px: float) -> void:
	_slide = px
	_fit_safe_area()

func go_back() -> void:
	Audio.play_ui("ui_back")
	if overlay:
		closed.emit()
		queue_free()
	else:
		UiKit.go(self, home if back_target.is_empty() or back_target == MENU else back_target)

## Android back gesture / button.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or not is_inside_tree() or top() != self:
		return
	if typing():
		stop_typing()
	elif can_go_back():
		go_back()

func can_go_back() -> bool:
	return back_button != null and back_button.visible and is_visible_in_tree() and top() == self

func _unhandled_input(event: InputEvent) -> void:
	if (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")) and can_go_back():
		get_viewport().set_input_as_handled()
		go_back()
