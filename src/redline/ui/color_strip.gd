class_name RedlineColorStrip
extends Range
## One channel of the paint picker (hue, richness or brightness): a wide gradient strip to drag with
## a thumb, or to nudge with left / right on a gamepad.

const SEGMENTS := 48
const KNOB_W := 14.0
const NUDGE := 0.02

var color_at: Callable = func(t: float) -> Color: return Color.from_hsv(t, 1.0, 1.0)  ## 0..1 -> Color

func _init() -> void:
	min_value = 0.0
	max_value = 1.0
	step = 0.001
	custom_minimum_size = Vector2(200, 48)
	focus_mode = Control.FOCUS_ALL
	value_changed.connect(func(_v: float) -> void: queue_redraw())

func _gui_input(event: InputEvent) -> void:
	var x := 0.0
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		x = (event as InputEventMouseButton).position.x
		grab_focus()
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		x = (event as InputEventMouseMotion).position.x
	elif event.is_action_pressed("ui_left", true) or event.is_action_pressed("ui_right", true):
		value += NUDGE if event.is_action_pressed("ui_right", true) else -NUDGE
		accept_event()
		return
	else:
		return
	value = clampf((x - KNOB_W * 0.5) / maxf(1.0, size.x - KNOB_W), 0.0, 1.0)
	accept_event()

func _draw() -> void:
	var w := size.x / SEGMENTS
	for i in SEGMENTS:
		draw_rect(Rect2(i * w, 10.0, w + 1.0, size.y - 20.0), color_at.call((i + 0.5) / SEGMENTS))
	var x := value * (size.x - KNOB_W)
	draw_rect(Rect2(x, 2.0, KNOB_W, size.y - 4.0), Color("0e1118"))
	draw_rect(Rect2(x + 2.0, 4.0, KNOB_W - 4.0, size.y - 8.0), Color.WHITE)
	if has_focus():
		draw_rect(Rect2(Vector2.ZERO, size), Color("ff8a1f"), false, 3.0)
