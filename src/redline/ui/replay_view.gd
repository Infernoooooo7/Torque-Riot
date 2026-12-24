class_name RedlineReplayView
extends Screen
## The replay's controls over the picture: where in the race, play, slow motion, camera and which car.
## They step aside while it plays; a tap brings them back.

const AWAY_S := 4.0
const BAR_H := 48.0

var replay: RedlineReplay
var _panel: Control
var _time: HSlider
var _clock: Label
var _play: Button
var _slow: Button
var _camera: Button
var _car: Label
var _left: float = AWAY_S
var _dragging: bool = false

func _init() -> void:
	title_text = "Replay"
	overlay = true
	name = "ReplayView"

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # made in code: it has no size of its own yet
	(find_child("Backdrop", false, false) as Control).visible = false
	(body.get_parent() as Control).visible = false
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := header.get_parent()
	(col as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	RedlineTab.spacer(col)
	var p := PanelContainer.new()
	p.name = "Controls"
	p.theme_type_variation = "RlGlassPanel"
	col.add_child(p)
	_panel = p
	var v := RedlineTab.column(p)
	var top := RedlineTab.row(v)
	_time = UiKit.slider(0.0, replay.length(), 0.05, 0.0, func(to: float) -> void: replay.seek(to))
	_time.name = "Time"
	_time.custom_minimum_size.y = BAR_H
	_time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time.drag_started.connect(func() -> void: _dragging = true)
	_time.drag_ended.connect(func(_changed: bool) -> void: _dragging = false)
	top.add_child(_time)
	_clock = RedlineTab.text(top, "", "RlValueLabel", "Clock")
	var h := RedlineTab.row(v)
	var wide := func(b: Button) -> Button:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return b
	_play = wide.call(RedlineTab.button(h, "Pause", "Play", func() -> void: replay.set_paused(not replay.paused), "RlPrimaryButton"))
	_slow = wide.call(RedlineTab.button(h, "Slow motion", "Slow", func() -> void: replay.set_slow(not replay.slow), "RlTabButton"))
	_slow.toggle_mode = true
	_camera = wide.call(RedlineTab.button(h, "", "Camera", replay.next_view))
	RedlineTab.button(h, "‹", "PreviousCar", replay.next_car.bind(-1), "RlArrowButton", Vector2(56, RedlineTab.ROW_H))
	_car = RedlineTab.text(h, "", "RlTextLabel", "Car")
	_car.custom_minimum_size.x = 190.0
	_car.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_car.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	RedlineTab.button(h, "›", "NextCar", replay.next_car, "RlArrowButton", Vector2(56, RedlineTab.ROW_H))

func _process(delta: float) -> void:
	if replay == null or not replay.playing:
		return
	_time.set_value_no_signal(replay.time)
	_clock.text = "%s / %s" % [RedlineCareer.clock(replay.time), RedlineCareer.clock(replay.length())]
	_play.text = "Play" if replay.paused else "Pause"
	_slow.set_pressed_no_signal(replay.slow)
	_camera.text = "Camera: %s" % RedlineReplay.VIEW_NAMES[RedlineReplay.VIEWS.find(replay.camera_view)]
	_car.text = replay.car_name(replay.watched)
	_left = AWAY_S if replay.paused or _dragging else _left - delta / maxf(Engine.time_scale, 0.01)
	frame.visible = _left > 0.0

## Any touch, key or button brings the controls back; one beside them while they show sends them away.
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton) or not event.is_pressed():
		return
	if _left <= 0.0:
		_left = AWAY_S
		get_viewport().set_input_as_handled()
	else:
		_left = AWAY_S

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_pressed() and not replay.paused:
		_left = 0.0
