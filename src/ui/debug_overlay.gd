class_name DebugOverlay
extends CanvasLayer
## F3 (keyboard) / three-finger tap (phone) toggles FPS, frame time, draw calls, preset (SPEC §8.4).
## 1.0.25: Settings > Graphics > Show FPS counter keeps a small "FPS / display Hz" readout on screen.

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
var counter: Label  ## the always-on FPS counter (1.0.25)
var _hz: float = 0.0
var _hz_t: float = 0.0
const COUNTER_EVERY := 0.5  ## s between counter updates
const HZ_EVERY := 2.0  ## s between display refresh-rate readings (a Java call on Android)
const COUNTER_MARGIN := Vector2(24, 150)  ## from the top-right corner, under the standings

func _ready() -> void:
	layer = 50
	label = Label.new()
	label.name = "Stats"
	label.position = Vector2(12, 200)
	label.theme_type_variation = "HudSmall"
	add_child(label)
	counter = Label.new()
	counter.name = "FpsCounter"
	counter.theme_type_variation = "HudSmall"
	counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counter.visible = false
	var own := CanvasLayer.new()  # its own layer: shown while the stats overlay is hidden
	own.name = "FpsLayer"
	own.layer = layer
	own.add_child(counter)
	add_child(own)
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
	_update_counter(delta)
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

## The counter's first line; `heat_cap` > 0 = the heat guard is limiting the cap to that.
static func counter_text(fps: int, hz: int, heat_cap: int) -> String:
	var t := "%d FPS · %d Hz" % [fps, hz]
	if heat_cap > 0:
		t += " · heat: limited to %d" % heat_cap
	return t

func _update_counter(delta: float) -> void:
	var on := bool(Prefs.get_value("access", "show_fps"))
	counter.visible = on
	if not on:
		return
	_hz_t -= delta
	if _hz_t <= 0.0:
		_hz_t = HZ_EVERY
		_hz = DisplayRate.current_hz()
	var vp := get_viewport().get_visible_rect().size
	counter.position = Vector2(vp.x - COUNTER_MARGIN.x - counter.size.x, COUNTER_MARGIN.y)
	counter.text = counter_text(int(round(Performance.get_monitor(Performance.TIME_FPS))), int(round(_hz)),
		GraphicsSettings.heat_limit())
	if not DisplayRate.status.is_empty():
		counter.text += "\n" + DisplayRate.status
