class_name Benchmark
extends Node3D
## Benchmark (SPEC §8.5): fixed 60 s bot match with 8 karts, the camera riding an autodriven kart,
## at a chosen preset. Writes user://benchmarks/<preset>.json {avg_fps, low1_fps, frame_ms_p99,
## draw_calls_avg, device, preset, frames, duration_s} and shows the numbers on screen.
## Since 2.14 also REDLINE (--mode=redline, or `game` from Settings) and the GPU's and CPU's own milliseconds.
## Args: --benchmark [--preset=MEDIUM] [--duration=60] [--map=id] [--mode=race] [--track=id] [--quit]

signal finished(result: Dictionary)

const DEFAULT_DURATION := 60.0
const WARMUP_S := 2.0
const REDLINE_TRACK := "crown_city"
const MENU := "res://src/ui/settings.tscn"  ## the in-app benchmark starts from Settings

static var last_report: String = ""  ## the phone report repeats it
static var game: String = "riot"  ## what the button in Settings asked for: riot or redline

var preset: String = "MEDIUM"
var map_id: String = "harbor"  ## --map=<id>; default: the player's Practice map
var duration: float = DEFAULT_DURATION
var quit_when_done: bool = false
var result: Dictionary = {}
var _session: MatchSession
var _frame_ms: PackedFloat32Array = []
var _gpu: float = 0.0
var _cpu: float = 0.0
var _draws: float = 0.0
var _objects: float = 0.0
var _prims: float = 0.0
var _elapsed: float = 0.0
var _label: Label
var _last_us: int = 0
var _saved_preset: String = ""
var _saved_overrides: Dictionary = {}

func _ready() -> void:
	var opts := LanTestAgent.parse_args(OS.get_cmdline_user_args())
	preset = str(opts.get("preset", GraphicsSettings.preset_name)).to_upper()
	map_id = str(opts.get("map", Prefs.get_value("profile", "practice_map")))
	duration = float(opts.get("duration", DEFAULT_DURATION))
	quit_when_done = opts.has("quit")
	# Measure the named preset exactly: custom overrides are set aside for the run and restored after.
	_saved_preset = GraphicsSettings.preset_name
	_saved_overrides = GraphicsSettings.overrides.duplicate()
	GraphicsSettings.overrides.clear()
	GraphicsSettings.preset_name = preset
	GraphicsSettings.apply()
	var mode := str(opts.get("mode", Redline.MODE if game == "redline" else "scrap_brawl"))
	var track := str(opts.get("track", REDLINE_TRACK if mode == Redline.MODE else RaceMode.DEFAULT_TRACK))
	if mode == Redline.MODE:
		map_id = track
	_session = MatchSession.new()
	add_child(_session)
	_session.setup(true, {"mode": mode, "bots": NetConstants.MAX_KARTS - 1, "seed": 4242,
		"round_time": duration + 30.0, "shift_interval": 20.0, "map": map_id, "track": track},
		{1: {"name": "Benchmark"}})
	_session.create_presentation(false)
	var driver := _session._make_bot(_session.local_kart_id, 3)
	_session.input_source = func(tick: int) -> InputFrame: return driver.think(_session.karts[_session.local_kart_id], tick)
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(20, 260)
	_label.theme_type_variation = "HudWeapon"
	layer.add_child(_label)

func _process(delta: float) -> void:
	if not result.is_empty():
		return
	_elapsed += delta
	# Wall-clock frame intervals: `delta` is smoothed/snapped to vsync by the engine, which would
	# hide hitches in p99 and 1% low.
	var now := Time.get_ticks_usec()
	var frame_ms := (now - _last_us) / 1000.0 if _last_us != 0 else delta * 1000.0
	_last_us = now
	if _elapsed < WARMUP_S:
		_label.text = "BENCHMARK %s — warming up" % preset
		return
	_frame_ms.append(frame_ms)
	var vp := get_viewport().get_viewport_rid()
	_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	_cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
	_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_objects += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_label.text = "BENCHMARK %s — %d s left" % [preset, int(ceil(duration + WARMUP_S - _elapsed))]
	if _elapsed >= duration + WARMUP_S:
		_finish()

static func summarize(frame_ms: PackedFloat32Array) -> Dictionary:
	var sorted := frame_ms.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	for v in sorted:
		total += v
	var avg_ms := total / maxf(1.0, n)
	var p99 := sorted[clampi(int(ceil(n * 0.99)) - 1, 0, n - 1)] if n > 0 else 0.0
	# 1% low: average FPS over the slowest 1% of frames.
	var worst := sorted.slice(maxi(0, n - maxi(1, int(n * 0.01))), n)
	var worst_total := 0.0
	for v in worst:
		worst_total += v
	var low1 := 1000.0 / maxf(0.001, worst_total / maxf(1.0, worst.size()))
	return {"avg_fps": 1000.0 / maxf(0.001, avg_ms), "low1_fps": low1, "frame_ms_p99": p99, "frames": n}

func _finish() -> void:
	result = summarize(_frame_ms)
	result["gpu_ms"] = _gpu / maxf(1.0, _frame_ms.size())
	result["draw_cpu_ms"] = _cpu / maxf(1.0, _frame_ms.size())
	result["draw_calls_avg"] = _draws / maxf(1.0, _frame_ms.size())
	result["objects_avg"] = _objects / maxf(1.0, _frame_ms.size())
	result["primitives_avg"] = _prims / maxf(1.0, _frame_ms.size())
	result["map"] = map_id
	result["preset"] = preset
	result["device"] = "%s / %s" % [OS.get_model_name(), RenderingServer.get_video_adapter_name()]
	result["duration_s"] = duration
	result["karts"] = _session.karts.size()
	DirAccess.make_dir_recursive_absolute("user://benchmarks")
	var path := "user://benchmarks/%s.json" % preset.to_lower()  # latest run at this preset
	for p: String in [path, "user://benchmarks/%s_%s.json" % [map_id, preset.to_lower()]]:  # + per map
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_string(JSON.stringify(result, "  "))
		f.close()
	result["path"] = ProjectSettings.globalize_path(path)
	_label.text = "BENCHMARK %s\navg %.1f fps · 1%% low %.1f fps · p99 %.1f ms\nGPU %.1f ms · drawing on the CPU %.1f ms · %d draw calls\nsaved %s" % [
		preset, result["avg_fps"], result["low1_fps"], result["frame_ms_p99"], result["gpu_ms"], result["draw_cpu_ms"], int(result["draw_calls_avg"]), path]
	last_report = "Benchmark %s %s: avg %.1f fps, slowest 1%% %.1f, GPU %.1f ms, CPU drawing %.1f ms" % [map_id, preset,
		result["avg_fps"], result["low1_fps"], result["gpu_ms"], result["draw_cpu_ms"]]
	print("BENCHMARK ", JSON.stringify(result))
	GraphicsSettings.preset_name = _saved_preset
	GraphicsSettings.overrides = _saved_overrides
	GraphicsSettings.apply()
	finished.emit(result)
	if quit_when_done:
		get_tree().quit(0)
		return
	var back := Button.new()
	back.name = "Back"
	back.text = "Back to menu"
	back.custom_minimum_size = UiKit.BUTTON_MIN
	back.position = Vector2(20, 400)
	back.pressed.connect(func() -> void: UiKit.go(self, MENU))
	_label.get_parent().add_child(back)
	back.grab_focus.call_deferred()
