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

func _ready() -> void:
	load_settings()
	apply()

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
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if current.render_scale < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = current.render_scale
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
