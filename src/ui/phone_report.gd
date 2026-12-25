class_name PhoneReport
extends RefCounted
## Settings > Copy phone report (PHONE-REPORT, post-1.0): a short plain-text report the owner pastes
## to the developer after a phone check. Offline: nothing is sent anywhere, the text only goes to
## the clipboard. build() is pure (tests feed a fixed snapshot); collect() reads the live game.
## Privacy: the device model is the only personal-ish value; no player name, IPs or file paths.

const TITLE := "Torque Riot phone report"
const NA := "n/a"
const COPIED_TEXT := "Copied — paste it to the developer"
const SEP := " · "
## Line labels in report order (the test checks every one is present).
const LINES: PackedStringArray = ["Game", "Device", "GPU", "Screen", "Frame rate", "Heat guard",
	"Graphics", "Textures", "Shaders prepared", "Steering", "Photos"]
## Snapshot keys collect() fills (a missing or null value reads "n/a").
const KEYS: PackedStringArray = ["game_version", "godot_version",
	"model", "os_name", "os_version", "cpu_count",
	"gpu_name", "gpu_vendor", "gpu_api", "render_method",
	"screen_size", "screen_hz", "panel_rates", "current_hz", "display_status",
	"fps_cap_chosen", "fps_cap_effective", "engine_max_fps", "fps_measured",
	"heat_guard", "thermal_raw", "thermal_applied",
	"preset", "preset_custom", "render_scale", "adaptive_scale", "adaptive_on",
	"tex_etc2", "tex_astc", "tex_astc_hdr", "skies_loaded", "skies_total",
	"shaders", "steering", "tilt_sensitivity", "tilt_neutral", "gravity",
	"photos", "photo_public", "matches", "last_stop", "errors", "deaths",
	"gpu_ms", "costs", "benchmark"]
## android.os.PowerManager THERMAL_STATUS_* names, from ThermalGuard.UNAVAILABLE (-1) up.
const THERMAL_NAMES: PackedStringArray = ["UNAVAILABLE", "NONE", "LIGHT", "MODERATE", "SEVERE",
	"CRITICAL", "EMERGENCY", "SHUTDOWN"]
## RenderingServer.has_os_feature names for the texture formats the APK ships (Godot 4.7).
const TEX_FEATURES := {"tex_etc2": "etc2", "tex_astc": "astc", "tex_astc_hdr": "astc_hdr"}
const SKY_DIR := "res://assets/hdri"
const SKY_EXT := ".hdr"
const PHOTO_EXT := ".png"

## The text the last copy put on the clipboard (headless has no clipboard; tests read this).
static var last_copied: String = ""

# ---------------------------------------------------------------- pure builder

static func build(s: Dictionary) -> String:
	var out: PackedStringArray = [TITLE]
	out.append(_line("Game", [_v(s, "game_version"), "Godot " + _v(s, "godot_version")]))
	out.append(_line("Device", [_v(s, "model"), _join_present([_v(s, "os_name"), _v(s, "os_version")]),
		"%s CPU cores" % _v(s, "cpu_count")]))
	out.append(_line("GPU", [_v(s, "gpu_name"), _v(s, "gpu_vendor"), "API " + _v(s, "gpu_api"),
		"%s renderer" % _v(s, "render_method")]))
	out.append(_line("Screen", [_size(s.get("screen_size")), "screen %s" % _hz(s.get("screen_hz")),
		"panel rates %s" % _rates(s.get("panel_rates")), "display now %s" % _hz(s.get("current_hz")),
		"refresh request: %s" % _v(s, "display_status")]))
	out.append(_line("Frame rate", ["cap chosen %s" % _cap(s.get("fps_cap_chosen")),
		"in use %s" % _cap(s.get("fps_cap_effective")), "Engine.max_fps %s" % _max_fps(s.get("engine_max_fps")),
		"measured %s FPS" % _round(s.get("fps_measured")), "GPU %s ms" % _num(s.get("gpu_ms"), 1)]))
	out.append(_line("Heat guard", [_on_off(s.get("heat_guard")),
		"thermal raw %s" % _thermal(s.get("thermal_raw")), "applied %s" % _thermal(s.get("thermal_applied"))]))
	var preset := _v(s, "preset")
	if s.get("preset_custom") == true:
		preset += " (custom)"
	out.append(_line("Graphics", [preset, "render scale %s" % _num(s.get("render_scale"), 2),
		"adaptive %s (%s)" % [_num(s.get("adaptive_scale"), 2), _on_off(s.get("adaptive_on"))]]))
	var skies := NA
	if s.get("skies_loaded") != null and s.get("skies_total") != null:
		skies = "%d/%d loaded" % [int(s["skies_loaded"]), int(s["skies_total"])]
	out.append(_line("Textures", ["ETC2 " + _yes_no(s.get("tex_etc2")), "ASTC " + _yes_no(s.get("tex_astc")),
		"ASTC HDR " + _yes_no(s.get("tex_astc_hdr")), "skies " + skies]))
	out.append(_line("Shaders prepared", [_v(s, "shaders")]))
	out.append(_line("Steering", [_v(s, "steering"), "sensitivity %s" % _num(s.get("tilt_sensitivity"), 2),
		"neutral %s°" % _num(s.get("tilt_neutral"), 1), "gravity " + _vec(s.get("gravity"))]))
	out.append(_line("Photos", ["%s saved" % _v(s, "photos"),
		"last capture also in Pictures: " + _yes_no(s.get("photo_public"))]))
	if not str(s.get("benchmark", "")).is_empty():
		out.append(str(s["benchmark"]))
	out.append_array(s.get("costs", PackedStringArray()))
	for m: String in s.get("matches", PackedStringArray()):
		out.append("Match: " + m)
	var stop := str(s.get("last_stop", ""))
	out.append("Stopped by itself: " + (stop if not stop.is_empty() else "no"))
	for d: String in s.get("deaths", PackedStringArray()):
		out.append("Android says: " + d)
	for e: String in s.get("errors", PackedStringArray()):
		out.append("Error: " + e)
	return "\n".join(out)

static func thermal_name(status: int) -> String:
	var i := status - ThermalGuard.UNAVAILABLE
	if i < 0 or i >= THERMAL_NAMES.size():
		return str(status)
	return "%s (%d)" % [THERMAL_NAMES[i], status]

static func _line(label: String, parts: Array) -> String:
	return label + ": " + SEP.join(PackedStringArray(parts))

static func _v(s: Dictionary, key: String) -> String:
	var x: Variant = s.get(key)
	if x == null or str(x).strip_edges().is_empty():
		return NA
	return str(x).strip_edges()

static func _join_present(parts: Array) -> String:
	var keep: PackedStringArray = []
	for p: String in parts:
		if p != NA:
			keep.append(p)
	return " ".join(keep) if not keep.is_empty() else NA

## A real number (int, or a finite float): NaN / INF from a display server read as n/a.
static func _finite(x: Variant) -> bool:
	return x is int or (x is float and is_finite(float(x)))

static func _num(x: Variant, decimals: int) -> String:
	if not _finite(x):
		return NA
	return String.num(float(x), decimals).pad_decimals(decimals)

static func _round(x: Variant) -> String:
	return str(roundi(float(x))) if _finite(x) else NA

static func _hz(x: Variant) -> String:
	if not _finite(x) or float(x) <= 0.0:
		return NA
	return "%d Hz" % roundi(float(x))

static func _cap(x: Variant) -> String:
	if not _finite(x):
		return NA
	return "Max (display)" if int(x) <= 0 else str(int(x))

static func _max_fps(x: Variant) -> String:
	if not _finite(x):
		return NA
	return "0 (no limit)" if int(x) <= 0 else str(int(x))

static func _rates(x: Variant) -> String:
	if not (x is PackedFloat32Array or x is Array):
		return NA
	var parts: PackedStringArray = []
	for r: Variant in x:
		if _finite(r) and float(r) > 0.0:
			parts.append(str(roundi(float(r))))
	return NA if parts.is_empty() else "/".join(parts)

static func _size(x: Variant) -> String:
	if not (x is Vector2i or x is Vector2):
		return NA
	var v := Vector2i(x)
	return NA if v.x <= 0 or v.y <= 0 else "%dx%d" % [v.x, v.y]

static func _vec(x: Variant) -> String:
	if not (x is Vector3):
		return NA
	var g: Vector3 = x
	return "(%.2f, %.2f, %.2f)" % [g.x, g.y, g.z]

static func _thermal(x: Variant) -> String:
	return thermal_name(int(x)) if _finite(x) else NA

static func _yes_no(x: Variant) -> String:
	return NA if not (x is bool) else ("yes" if x else "no")

static func _on_off(x: Variant) -> String:
	return NA if not (x is bool) else ("on" if x else "off")

# ---------------------------------------------------------------- live collector

## Fills every KEYS entry from the running game (null where the value can't be read).
static func collect(with_skies: bool = true) -> Dictionary:
	var s := {}
	s["game_version"] = str(ProjectSettings.get_setting("application/config/version", ""))
	s["godot_version"] = str(Engine.get_version_info().get("string", ""))
	s["model"] = OS.get_model_name()
	s["os_name"] = OS.get_name()
	s["os_version"] = OS.get_version()
	s["cpu_count"] = OS.get_processor_count()
	s["gpu_name"] = RenderingServer.get_video_adapter_name()
	s["gpu_vendor"] = RenderingServer.get_video_adapter_vendor()
	s["gpu_api"] = RenderingServer.get_video_adapter_api_version()
	s["render_method"] = RenderingServer.get_current_rendering_method()
	s["screen_size"] = DisplayServer.screen_get_size()
	s["screen_hz"] = DisplayServer.screen_get_refresh_rate()
	s["panel_rates"] = DisplayRate.supported
	s["current_hz"] = DisplayRate.current_hz()
	s["display_status"] = DisplayRate.status
	var gs := GraphicsSettings
	var cur := gs.current
	s["fps_cap_chosen"] = cur.fps_cap if cur != null else null
	s["fps_cap_effective"] = gs.effective_fps_cap()
	s["engine_max_fps"] = Engine.max_fps
	s["fps_measured"] = Performance.get_monitor(Performance.TIME_FPS)
	s["gpu_ms"] = RenderingServer.viewport_get_measured_render_time_gpu(gs.get_viewport().get_viewport_rid())
	s["benchmark"] = Benchmark.last_report
	s["costs"] = EffectCost.last_report
	s["heat_guard"] = gs.heat_guard_on()
	s["thermal_raw"] = gs.thermal.status if gs.thermal != null else null
	s["thermal_applied"] = gs.thermal.applied if gs.thermal != null else null
	s["preset"] = gs.preset_name
	s["preset_custom"] = not gs.overrides.is_empty()
	s["render_scale"] = cur.render_scale if cur != null else null
	s["adaptive_scale"] = gs.adaptive_scale
	s["adaptive_on"] = gs.adaptive_active()
	for key: String in TEX_FEATURES:
		s[key] = RenderingServer.has_os_feature(TEX_FEATURES[key])
	if with_skies:
		var skies := sky_counts()
		s["skies_loaded"] = skies.x
		s["skies_total"] = skies.y
	s["shaders"] = ShaderPrep.report()
	var steering := str(Prefs.get_value("access", "steering"))
	s["steering"] = steering
	s["tilt_sensitivity"] = float(Prefs.get_value("access", "tilt_sensitivity"))
	s["tilt_neutral"] = float(Prefs.get_value("access", "tilt_neutral"))
	s["gravity"] = TiltSteer.read_gravity() if steering == "tilt" else null
	s["matches"] = BlackBox.matches
	s["last_stop"] = BlackBox.last_stop
	s["errors"] = BlackBox.errors.lines()
	CrashCard.ask_android()
	s["deaths"] = BlackBox.deaths
	s["photos"] = photo_count()
	s["photo_public"] = null if PhotoMode.last_saved_path.is_empty() else not PhotoMode.last_public_path.is_empty()
	return s

## (loaded, total) sky panoramas: each one shipped must load as a texture on this GPU.
static func sky_counts() -> Vector2i:
	var total := 0
	var loaded := 0
	for f in ResourceLoader.list_directory(SKY_DIR):
		if not f.ends_with(SKY_EXT) or f.contains(RedlineSky.FINE):  # loading all the 8K ones takes too long
			continue
		total += 1
		var tex := ResourceLoader.load(SKY_DIR.path_join(f)) as Texture2D
		if tex != null and tex.get_width() > 0:
			loaded += 1
	return Vector2i(loaded, total)

static func photo_count() -> int:
	var n := 0
	if not DirAccess.dir_exists_absolute(PhotoMode.PHOTO_DIR):
		return n
	for f in DirAccess.get_files_at(PhotoMode.PHOTO_DIR):
		if f.ends_with(PHOTO_EXT):
			n += 1
	return n

## Collect, build, put on the clipboard. Returns the text.
static func copy_to_clipboard() -> String:
	return put_on_clipboard(build(collect()))

static func put_on_clipboard(text: String) -> String:
	DisplayServer.clipboard_set(text)
	last_copied = text
	return text
