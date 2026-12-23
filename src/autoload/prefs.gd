extends Node
## Autoload "Prefs": player preferences other than graphics (GraphicsSettings owns those): audio
## bus volumes, touch layout, accessibility and the garage profile. Saved to user://settings.cfg
## next to the graphics section; only values that differ from data/prefs_defaults.tres matter, but
## everything set is written so the file is readable.

signal changed(section: String, key: String)

const SAVE_PATH := "user://settings.cfg"
const DEFAULTS: PrefsDefaults = preload("res://data/prefs_defaults.tres")
const GARAGE: GarageOptions = preload("res://data/garage.tres")
const PALETTES: TeamPalettes = preload("res://data/team_palettes.tres")
const SECTIONS: PackedStringArray = ["audio", "touch", "access", "profile"]

var save_path: String = SAVE_PATH  ## tests point this elsewhere
var _values: Dictionary = {}  ## section -> {key -> value}

func _ready() -> void:
	load_prefs()
	apply_all()

func get_value(section: String, key: String) -> Variant:
	var s: Dictionary = _values.get(section, {})
	if s.has(key):
		return s[key]
	return (DEFAULTS.sections.get(section, {}) as Dictionary).get(key)

func set_value(section: String, key: String, value: Variant, save: bool = true) -> void:
	if not _values.has(section):
		_values[section] = {}
	_values[section][key] = value
	_apply(section, key)
	if save:
		save_prefs()
	changed.emit(section, key)

## Drop every change in a section (e.g. "Reset layout").
func reset_section(section: String) -> void:
	_values.erase(section)
	for key: String in (DEFAULTS.sections.get(section, {}) as Dictionary):
		_apply(section, key)
	save_prefs()
	changed.emit(section, "")

func save_prefs() -> void:
	var cfg := ConfigFile.new()
	cfg.load(save_path)  # keep the graphics section
	for section: String in SECTIONS:
		if cfg.has_section(section):
			cfg.erase_section(section)
		for key: String in (_values.get(section, {}) as Dictionary):
			cfg.set_value(section, key, _values[section][key])
	cfg.save(save_path)

func load_prefs() -> void:
	_values.clear()
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK:
		return
	for section: String in SECTIONS:
		if not cfg.has_section(section):
			continue
		_values[section] = {}
		for key: String in cfg.get_section_keys(section):
			_values[section][key] = cfg.get_value(section, key)

func apply_all() -> void:
	for section: String in SECTIONS:
		for key: String in (DEFAULTS.sections.get(section, {}) as Dictionary):
			_apply(section, key)

func _apply(section: String, key: String) -> void:
	match section:
		"audio":
			Audio.set_user_volume(key, float(get_value(section, key)))
		"access":
			if key == "ui_scale" and is_inside_tree():
				get_tree().root.content_scale_factor = float(get_value(section, key))
			elif key == "heat_guard":
				GraphicsSettings.refresh_frame_cap()  # off = the chosen cap at once
		"profile":
			if key == "name":
				Net.local_name = driver_name()

# ---------------------------------------------------------------- typed helpers

func driver_name() -> String:
	var n := str(get_value("profile", "name")).strip_edges().left(GARAGE.max_name_length)
	return n if not n.is_empty() else str(DEFAULTS.sections["profile"]["name"])

## The look sent with the player over LAN: {"paint", "decal", "horn"} as indices into GARAGE.
func look() -> Dictionary:
	return {"paint": int(get_value("profile", "paint")), "decal": int(get_value("profile", "decal")),
		"horn": int(get_value("profile", "horn")), "car": int(get_value("profile", "car")),
		"finish": int(get_value("profile", "finish")),
		"rim": int(get_value("profile", "rim")), "caliper": int(get_value("profile", "caliper")),
		RedlineCars.LOOK_KEY: RedlineProfile.player_look()}  # 2.0: the REDLINE car, paint and upgrades

func team_colors() -> PackedColorArray:
	return PALETTES.colors(str(get_value("access", "palette")))

func shake_scale() -> float:
	return clampf(float(get_value("access", "shake")), 0.0, 1.0)

func flash_scale() -> float:
	return clampf(float(get_value("access", "flash")), 0.0, 1.0)

## Vibration strength 0..1 (0 = off). Android vibrates for a duration, so this scales the length.
func haptics_scale() -> float:
	return clampf(float(get_value("access", "haptics")), 0.0, 1.0)

## One buzz for something on the screen, `ms` long at full strength.
func vibrate(ms: int) -> void:
	var scaled := int(round(ms * haptics_scale()))
	if scaled > 0:
		Input.vibrate_handheld(scaled)

func captions_on() -> bool:
	return bool(get_value("access", "captions"))

func reduced_motion() -> bool:
	return bool(get_value("access", "reduced_motion"))
