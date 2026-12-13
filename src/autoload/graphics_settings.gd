extends Node
## Autoload "GraphicsSettings" (SPEC §8.2): LOW / MEDIUM / HIGH / ULTRA + custom overrides, applied
## at runtime and saved to user://settings.cfg. Scene nodes (arena lights, karts, VFX) listen to
## `changed` and read `current` for what they control.

signal changed(preset: GraphicsPreset)

const SAVE_PATH := "user://settings.cfg"
const SECTION := "graphics"
const PRESETS: GraphicsPresetSet = preload("res://data/graphics_presets.tres")

var preset_name: String = PRESETS.default_preset
var overrides: Dictionary = {}  ## field -> value ("custom" settings on top of the preset)
var current: GraphicsPreset
var save_path: String = SAVE_PATH  ## tests point this elsewhere

## Adaptive resolution (owner: "doesn't drop frames in ultra"): every ADAPT_PERIOD the viewport's
## measured GPU time is compared with the frame budget of the target rate and the render scale nudged.
const ADAPT_PERIOD := 0.5  ## s between decisions
const ADAPT_HIGH := 0.9  ## GPU time above this share of the budget: lower the scale
const ADAPT_LOW := 0.65  ## below this share: raise it again
const ADAPT_STEP_DOWN := 0.05
const ADAPT_STEP_UP := 0.025  ## climb back slower than we drop (no oscillation)
const FALLBACK_HZ := 60.0
var adaptive_scale: float = 1.0  ## the scale in use now (<= the preset's render_scale)
var _adapt_clock: float = 0.0
var _gpu_ms_sum: float = 0.0
var _gpu_samples: int = 0

func _ready() -> void:
	preset_name = default_preset_for(is_desktop())
	load_settings()
	if not is_desktop() and PRESETS.find(preset_name) != null and PRESETS.find(preset_name).desktop_only:
		preset_name = PRESETS.default_preset  # a PC-only preset never runs on a phone
	apply()

## PC (Windows/Linux/macOS) vs phone. PC gets Forward+ and the EPIC preset.
static func is_desktop() -> bool:
	return not OS.has_feature("mobile")

## Presets offered on this platform, in quality order.
static func preset_names(desktop: bool) -> PackedStringArray:
	var out: PackedStringArray = []
	for p in PRESETS.presets:
		if desktop or not p.desktop_only:
			out.append(p.name)
	return out

## First-run preset: EPIC on a PC, the data default on phones.
static func default_preset_for(desktop: bool) -> String:
	return "EPIC" if desktop and PRESETS.find("EPIC") != null else PRESETS.default_preset

## Pure step rule (tested): the next render scale for a measured GPU time against the budget.
static func next_render_scale(scale: float, gpu_ms: float, budget_ms: float, min_scale: float, max_scale: float) -> float:
	var next := scale
	if gpu_ms > budget_ms * ADAPT_HIGH:
		next = scale - ADAPT_STEP_DOWN
	elif gpu_ms < budget_ms * ADAPT_LOW:
		next = scale + ADAPT_STEP_UP
	return clampf(next, minf(min_scale, max_scale), max_scale)  # a lower chosen scale wins over the floor

## Target frame rate: the cap, or the display's refresh rate when uncapped.
func target_fps() -> float:
	if current != null and current.fps_cap > 0:
		return float(current.fps_cap)
	var hz := DisplayServer.screen_get_refresh_rate()
	return hz if hz > 1.0 else FALLBACK_HZ

func _process(delta: float) -> void:
	if current == null or not current.adaptive_resolution or DisplayServer.get_name() == "headless":
		return
	var vp := get_viewport()
	_gpu_ms_sum += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
	_gpu_samples += 1
	_adapt_clock += delta
	if _adapt_clock < ADAPT_PERIOD:
		return
	var gpu_ms := _gpu_ms_sum / maxf(1.0, _gpu_samples)
	_adapt_clock = 0.0
	_gpu_ms_sum = 0.0
	_gpu_samples = 0
	if gpu_ms <= 0.0:
		return  # no GPU timing on this device: leave the preset's scale alone
	var next := next_render_scale(adaptive_scale, gpu_ms, 1000.0 / target_fps(), current.adaptive_min_scale, current.render_scale)
	if not is_equal_approx(next, adaptive_scale):
		adaptive_scale = next
		vp.scaling_3d_scale = adaptive_scale

## The effective preset = base preset + custom overrides.
func effective() -> GraphicsPreset:
	var base := PRESETS.find(preset_name)
	if base == null:
		base = PRESETS.find(PRESETS.default_preset)
	var p: GraphicsPreset = base.duplicate()
	for k: String in overrides:
		if k in p:
			p.set(k, overrides[k])
	return p

func set_preset(p_name: String, clear_custom: bool = true) -> void:
	preset_name = p_name
	if clear_custom:
		overrides.clear()
	apply()
	save_settings()

func set_override(field: String, value: Variant) -> void:
	overrides[field] = value
	apply()
	save_settings()

func apply() -> void:
	current = effective()
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR  # FSR is Forward+-only (DECISIONS audit)
		vp.scaling_3d_scale = current.render_scale
		adaptive_scale = current.render_scale
		_adapt_clock = 0.0  # fresh measurements for the new settings
		_gpu_ms_sum = 0.0
		_gpu_samples = 0
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), current.adaptive_resolution)
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi([0, 2, 4].find(current.msaa), 0, 2)]
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if current.fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size(current.shadow_atlas, true)
	# Headless (tests, dedicated host) must not be throttled by a display frame cap.
	Engine.max_fps = current.fps_cap if DisplayServer.get_name() != "headless" else 0
	changed.emit(current)

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(save_path)
	cfg.set_value(SECTION, "preset", preset_name)
	cfg.set_value(SECTION, "overrides", overrides)
	cfg.save(save_path)

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK:
		return
	preset_name = str(cfg.get_value(SECTION, "preset", preset_name))
	overrides = cfg.get_value(SECTION, "overrides", {})
