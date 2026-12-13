class_name DebugOverlay
extends CanvasLayer
## F3 (keyboard) / three-finger tap (phone) toggles FPS, frame time, draw calls, preset (SPEC §8.4).

const SAMPLE_S := 0.5

var label: Label
var _t: float = 0.0
var _touches: Dictionary = {}
var _last_us: int = 0
var _sum_ms: float = 0.0
var _worst_ms: float = 0.0
var _n: int = 0
var frame_avg_ms: float = 0.0  ## measured wall-clock frame interval over the last sample window
var frame_worst_ms: float = 0.0

func _ready() -> void:
	layer = 50
	label = Label.new()
	label.name = "Stats"
	label.position = Vector2(12, 200)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	visible = false

func toggle() -> void:
	visible = not visible

func _input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).physical_keycode == KEY_F3:
		toggle()
	elif event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = true
			if _touches.size() == 3:
				toggle()
		else:
			_touches.erase(t.index)

func stats_text() -> String:
	var fps := Performance.get_monitor(Performance.TIME_FPS)
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var preset := GraphicsSettings.preset_name + (" (custom)" if not GraphicsSettings.overrides.is_empty() else "")
	return "FPS %d  frame %.1f ms (worst %.1f)\ndraw calls %d  tris %dk\npreset %s  %s" % [fps, frame_avg_ms, frame_worst_ms, draws,
		int(prims / 1000.0), preset, RenderingServer.get_video_adapter_name()]

func _process(delta: float) -> void:
	if not visible:
		_last_us = 0
		return
	var now := Time.get_ticks_usec()
	if _last_us != 0:
		var ms := (now - _last_us) / 1000.0
		_sum_ms += ms
		_worst_ms = maxf(_worst_ms, ms)
		_n += 1
	_last_us = now
	_t -= delta
	if _t <= 0.0 and _n > 0:
		_t = SAMPLE_S
		frame_avg_ms = _sum_ms / _n
		frame_worst_ms = _worst_ms
		_sum_ms = 0.0
		_worst_ms = 0.0
		_n = 0
		label.text = stats_text()
