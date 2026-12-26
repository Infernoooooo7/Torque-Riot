extends Node
## Autoload "GraphicsSettings" (SPEC §8.2): LOW / MEDIUM / HIGH / ULTRA + custom overrides, applied
## at runtime and saved to user://settings.cfg. Scene nodes (arena lights, karts, VFX) listen to
## `changed` and read `current` for what they control.

signal changed(preset: GraphicsPreset)
## Heat guard: the frame cap in use changed. `heat_cap` > 0 = heat is limiting the cap to that.
signal frame_cap_changed(cap: int, heat_cap: int)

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
## A race this slow is worse than a soft picture (2.0.7): after RESCUE_AFTER slow periods in a row the
## scale may go below the preset's floor.
const RESCUE_FPS := 48.0
const RESCUE_AFTER := 4
const RESCUE_SCALE := 0.5
## Still that slow at the softest picture (2.2.3): after RELIEF_AFTER slow periods the next step of the presets'
## `relief` goes, until the player chooses graphics again.
const RELIEF_AFTER := 10
const RELIEF_GPU_MS := 1000.0 / RESCUE_FPS * 0.9  ## a graphics chip busier than this is what holds the race up
var relief: int = 0  ## steps given up now
var _slow_periods: int = 0
var adaptive_scale: float = 1.0  ## the scale in use now (<= the preset's render_scale)
var _adapt_clock: float = 0.0
var _gpu_ms_sum: float = 0.0
var _gpu_samples: int = 0

## Heat guard (HEAT-GUARD): Android's thermal status lowers the cap in use (never the saved choice).
var thermal: ThermalGuard = ThermalGuard.new()
var _applied_cap: int = -1  ## the effective cap last applied (-1 = none yet)

func _ready() -> void:
	if get_viewport() != null:
		_default_aniso = get_viewport().anisotropic_filtering_level  # what presets without a choice keep
	preset_name = first_run_preset()  # a saved choice (load_settings) wins
	load_settings()
	apply()

## Pure step rule (tested): the next render scale for a measured GPU time against the budget.
static func next_render_scale(scale: float, gpu_ms: float, budget_ms: float, min_scale: float, max_scale: float) -> float:
	var next := scale
	if gpu_ms > budget_ms * ADAPT_HIGH:
		next = scale - ADAPT_STEP_DOWN
	elif gpu_ms < budget_ms * ADAPT_LOW:
		next = scale + ADAPT_STEP_UP
	return clampf(next, minf(min_scale, max_scale), max_scale)  # a lower chosen scale wins over the floor

## Pure rule (tested): how long the GPU was busy per frame. A driver without timing (0) is judged by the frame rate
## while that is poor; 0 = unknown, leave the scale alone.
static func busy_ms(gpu_ms: float, fps: float) -> float:
	if gpu_ms > 0.0:
		return gpu_ms
	return 1000.0 / maxf(fps, 1.0) if fps < RESCUE_FPS else 0.0

## Pure rule (tested): the lowest scale allowed after this many slow periods in a row.
static func floor_scale(preset_floor: float, slow_periods: int) -> float:
	return minf(preset_floor, RESCUE_SCALE) if slow_periods >= RESCUE_AFTER else preset_floor

## Pure rule (tested): time to give up the next effect?
static func relief_due(gpu_ms: float, slow_periods: int, scale: float) -> bool:
	return slow_periods >= RELIEF_AFTER and scale <= RESCUE_SCALE + 0.001 and gpu_ms > RELIEF_GPU_MS

func relieve() -> void:
	var now := effective()
	var helps := false
	while not helps:  # a step whose settings are off already would only cost time
		if relief >= PRESETS.relief.size():
			return
		var step: Dictionary = PRESETS.relief[relief]
		helps = step.keys().any(func(key: String) -> bool: return now.get(key) != step[key])
		relief += 1
	var soft := adaptive_scale
	var race := get_tree().current_scene if is_inside_tree() else null
	apply(race != null)
	if race != null and not race.tree_exited.is_connected(_apply_slow_ones):
		race.tree_exited.connect(_apply_slow_ones, CONNECT_ONE_SHOT)
	adaptive_scale = minf(soft, current.render_scale)
	if get_viewport() != null:
		get_viewport().scaling_3d_scale = adaptive_scale
	_slow_periods = 0

## Target frame rate: the cap, or the display's refresh rate when uncapped.
func target_fps() -> float:
	var cap := effective_fps_cap()
	if cap > 0:
		return float(cap)
	var hz := DisplayServer.screen_get_refresh_rate()
	return hz if hz > 1.0 else FALLBACK_HZ

func _process(delta: float) -> void:
	thermal_tick(delta)
	if current == null or not adaptive_active() or DisplayServer.get_name() == "headless":
		return
	var vp := get_viewport()
	_gpu_ms_sum += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
	_gpu_samples += 1
	_adapt_clock += delta
	if _adapt_clock < ADAPT_PERIOD:
		return
	var fps := _gpu_samples / _adapt_clock
	_slow_periods = _slow_periods + 1 if fps < minf(RESCUE_FPS, target_fps() * ADAPT_HIGH) else 0
	var gpu_ms := busy_ms(_gpu_ms_sum / maxf(1.0, _gpu_samples), fps)
	_adapt_clock = 0.0
	_gpu_ms_sum = 0.0
	_gpu_samples = 0
	if gpu_ms <= 0.0:
		return  # no GPU timing on this device, and smooth: leave the scale alone
	var next := next_render_scale(adaptive_scale, gpu_ms, 1000.0 / target_fps(), minf(floor_scale(current.adaptive_min_scale, _slow_periods), adaptive_scale), current.render_scale)  # out of a rescue step by step, never in one jump
	if not is_equal_approx(next, adaptive_scale):
		adaptive_scale = next
		vp.scaling_3d_scale = adaptive_scale
	if relief_due(gpu_ms, _slow_periods, adaptive_scale):
		relieve()

## The 3D car in a menu costs what the player's graphics choice allows (2.0.1: it used to draw at the
## phone's full resolution, with 4x edge smoothing in REDLINE, whatever the preset said).
const MENU_MAX_HEIGHT := 900.0  ## px of 3D: more isn't visible behind a menu
const MENU_MAX_MSAA := Viewport.MSAA_2X

## Pure rule (tested): render scale for a menu view this many pixels high.
static func menu_scale(height: float, preset_scale: float) -> float:
	return minf(preset_scale, MENU_MAX_HEIGHT / maxf(height, 1.0))

func tune_menu_view(vp: SubViewport) -> void:
	var fit := func() -> void:
		if current != null:
			vp.scaling_3d_scale = menu_scale(vp.size.y, current.render_scale)
	vp.msaa_3d = mini([0, 2, 4].find(current.msaa), MENU_MAX_MSAA) as Viewport.MSAA if current != null else Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if vp.msaa_3d == Viewport.MSAA_DISABLED else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.size_changed.connect(fit)
	fit.call()

## Presets this build offers: the Forward+-only CINEMATIC preset only in the cinematic build (0.14.4).
func available_presets(cinematic: bool = OS.has_feature("cinematic")) -> PackedStringArray:
	var out := PackedStringArray()
	for p in PRESETS.presets:
		if cinematic or not p.forward_plus_only:
			out.append(p.name)
	return out

## The preset a fresh install starts on: the cinematic build exists to show CINEMATIC.
func first_run_preset(cinematic: bool = OS.has_feature("cinematic")) -> String:
	for p in PRESETS.presets:
		if cinematic and p.forward_plus_only:
			return p.name
	return PRESETS.default_preset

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
	relief = 0
	preset_name = p_name
	if clear_custom:
		overrides.clear()
	apply()
	save_settings()

func set_override(field: String, value: Variant) -> void:
	overrides[field] = value
	relief = 0
	apply()
	save_settings()

var shadow_quality: int = -1  ## last applied sun shadow filter (0.14.1); -1 = none yet
## Another value here and the engine builds its pipelines anew, while the picture stands still. So what a race gives up
## of these waits until it is over (2.14.0).
const NEEDS_NEW_PIPELINES: PackedStringArray = ["msaa", "fxaa", "soft_shadows"]

## `racing`: leave out what would make the race stand still.
func apply(racing: bool = false) -> void:
	current = PRESETS.relieved(effective(), relief)
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR  # FSR is Forward+-only (DECISIONS audit)
		vp.scaling_3d_scale = current.render_scale
		adaptive_scale = current.render_scale
		_adapt_clock = 0.0  # fresh measurements for the new settings
		_gpu_ms_sum = 0.0
		_gpu_samples = 0
		vp.anisotropic_filtering_level = ANISO.get(current.anisotropy, _default_aniso)  # 1.0.25
		vp.mesh_lod_threshold = current.lod_threshold
	RenderingServer.directional_shadow_atlas_set_size(current.shadow_atlas, true)
	if not racing:
		_apply_slow_ones()
	SurfaceValues.apply(current)
	ShadeValues.apply(current)
	EdgeLight.apply(current)
	SoftLight.apply(current)
	Roadside.live(current)
	get_tree().set_group(BakedAO.GROUP, &"visible", current.occlusion)
	_applied_cap = -1
	refresh_frame_cap()
	changed.emit(current)

func _apply_slow_ones() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi([0, 2, 4].find(current.msaa), 0, 2)]
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if current.fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	var filter: int = [RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][clampi(current.soft_shadows, 0, 3)]
	if filter != shadow_quality:
		_filter_shadows(filter)

## Godot 4.7.2 throws every pipeline away here, even when the filter stays the same.
func _filter_shadows(quality: int) -> void:
	shadow_quality = quality
	RenderingServer.directional_soft_shadow_filter_set_quality(quality)
	_swept_at = RunStats.pipelines()

const MOST_PIPELINES := 1000  ## a match on HIGH builds about 400, the next map 50 to 230 more
var _swept_at: int = 0  ## how many had been built when they were last thrown away

## ShaderKeep lets pipelines outlive a match, and each takes memory. With too many of them all go, in the dark between two
## screens, and the next one builds its own.
func sweep_pipelines(kept: int = pipelines_kept()) -> void:
	if kept > MOST_PIPELINES:
		_filter_shadows(shadow_quality)

func pipelines_kept() -> int:
	return RunStats.pipelines() - _swept_at

# ---------------------------------------------------------------- heat guard

func heat_guard_on() -> bool:
	return bool(Prefs.get_value("access", "heat_guard"))

## The cap in use: the player's choice, lowered by the heat guard while the phone is hot.
func effective_fps_cap() -> int:
	var chosen := current.fps_cap if current != null else 0
	if thermal == null or thermal.applied < thermal.rules.moderate_status or not heat_guard_on():
		return chosen
	return ThermalGuard.effective_cap(chosen, DisplayRate.supported, thermal.applied, thermal.rules)

## The cap heat is limiting the game to, or 0 when the heat guard isn't limiting.
func heat_limit() -> int:
	var chosen := current.fps_cap if current != null else 0
	var cap := effective_fps_cap()
	return cap if cap != chosen else 0

## Adaptive resolution runs when the preset asks for it, or while the phone is SEVERE or hotter.
func adaptive_active() -> bool:
	if current == null:
		return false
	return current.adaptive_resolution or _sharper_than_preset() or (heat_limit() > 0 and ThermalGuard.is_severe(thermal.applied, thermal.rules))

## A light preset with the render scale turned up by hand gives its frame rate away: let it adapt.
func _sharper_than_preset() -> bool:
	var base := PRESETS.find(preset_name)
	return base != null and current.render_scale > base.render_scale + 0.001

## Advance the heat guard; re-applies the cap when its status changes (tests tick by hand).
func thermal_tick(delta: float) -> void:
	if thermal != null and thermal.tick(delta):
		refresh_frame_cap()

## Apply the effective cap (Engine.max_fps, display refresh rate) without touching the saved choice.
func refresh_frame_cap() -> void:
	if current == null:
		return
	var cap := effective_fps_cap()
	var vp := get_viewport()
	if vp != null:
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)  # the phone report tells it too
		if not adaptive_active() and not is_equal_approx(adaptive_scale, current.render_scale):
			adaptive_scale = current.render_scale  # cooled down: the preset's scale again
			vp.scaling_3d_scale = adaptive_scale
	if cap == _applied_cap:
		return
	_applied_cap = cap
	# Headless (tests, dedicated host) must not be throttled by a display frame cap.
	Engine.max_fps = cap if DisplayServer.get_name() != "headless" else 0
	_ask_refresh(cap)
	frame_cap_changed.emit(cap, heat_limit())

## 1.0.25: ask Android for the refresh rate the cap needs; 1.0.36: then read back what the display did
## (the counter says when the phone kept a lower rate), and ask again whenever the game comes back.
func _ask_refresh(cap: int) -> void:
	DisplayRate.request.call_deferred(cap)
	if is_inside_tree() and OS.get_name() == "Android":
		get_tree().create_timer(DisplayRate.CHECK_AFTER_S).timeout.connect(func() -> void:
			var note := DisplayRate.verdict(DisplayRate.requested_hz, DisplayRate.current_hz())
			if not note.is_empty():
				DisplayRate.status = note)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if current != null:
			_ask_refresh(effective_fps_cap())

const ANISO := {2: Viewport.ANISOTROPY_2X, 4: Viewport.ANISOTROPY_4X, 8: Viewport.ANISOTROPY_8X, 16: Viewport.ANISOTROPY_16X}
var _default_aniso: Viewport.AnisotropicFiltering = Viewport.ANISOTROPY_4X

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
