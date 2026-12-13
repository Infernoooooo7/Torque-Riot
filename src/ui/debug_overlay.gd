class_name DebugOverlay
extends CanvasLayer
## F3 (keyboard) / three-finger tap (phone) toggles FPS, frame time, draw calls, preset (SPEC §8.4).

const SAMPLE_S := 0.5

var label: Label
var _t: float = 0.0
var _touches: Dictionary = {}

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
	var frame_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var preset := GraphicsSettings.preset_name + (" (custom)" if not GraphicsSettings.overrides.is_empty() else "")
	return "FPS %d  frame %.1f ms\ndraw calls %d  tris %dk\npreset %s  %s" % [fps, 1000.0 / maxf(fps, 1.0), draws,
		int(prims / 1000.0), preset, RenderingServer.get_video_adapter_name()]

func _process(delta: float) -> void:
	if not visible:
		return
	_t -= delta
	if _t <= 0.0:
		_t = SAMPLE_S
		label.text = stats_text()
