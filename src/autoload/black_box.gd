extends Node
## Autoload "BlackBox" (2.2.3): what a phone report needs after a crash or a slow match. It keeps where the
## player is in a small file, so a game that stopped without being closed knows about it at the next start,
## and how the last matches ran. Nothing leaves the phone: Settings > Copy phone report shows it.

const SECTION := "run"
const HISTORY := "history"
const KEEP_MATCHES := 4
const WRITE_EVERY := 10.0  ## s between writes during a match
const SETTLE := 3.0  ## s of a match that don't count: the light still opens onto it
## How a page the game died on opens from then on: FULL, PLAIN (nothing in 3D), BARE (no pictures either). A new build alone
## doesn't try the full page again (2.14.0 and 2.15.0 did, and closed again): only a page that is drawn another way does, and
## then its number here goes up.
const FULL := 0
const PLAIN := 1
const BARE := 2
const RECIPES := {"main_menu": 1}
## A page that closed the game opens as another one from then on (2.17.1).
const STAND_INS := {"main_menu": "res://src/ui/riot_simple.tscn"}
## Where a page is known to close the game (the owner's phone, 2.13 to 2.17), even if this file is lost. Out again once the cause is found.
const CLOSES_ON := {"main_menu": ["Adreno (TM) 829"]}
const FONTS: PackedStringArray = ["res://assets/fonts/barlowsemicondensed/BarlowSemiCondensed-Medium.ttf",
	"res://assets/fonts/barlowsemicondensed/BarlowSemiCondensed-SemiBold.ttf", "res://assets/fonts/sairastencilone/SairaStencilOne-Regular.ttf"]
const SAMPLE_EVERY := 15  ## frames between looks at the engine's own clocks

var save_path: String = "user://black_box.cfg"
var last_stop: String = ""  ## "" = the game has always been closed properly
var matches: PackedStringArray = []  ## newest first
var died: Dictionary = {}  ## page the game stopped on by itself -> the build that found out (2.13.1)
var cares: Dictionary = {}  ## page -> [how carefully it opens now, which recipe of the page that is for] (2.16)
var trying: String = ""  ## a page the player wants to try as it is once more (2.17.1)
var just_died: bool = false  ## the last run ended by itself: CrashCard tells
var deaths: PackedStringArray = []  ## what Android said about it, kept
var errors := ErrorTrail.new()

var _file := ConfigFile.new()
var _session: MatchSession
var _place: String = ""
var _match: String = ""  ## the running match's name: the player may be on the way out already
var _stats: RunStats
var _age: float = 0.0
var _since_write: float = 0.0
var _last_us: int = 0
var _sums := {"gpu": 0.0, "draw": 0.0, "logic": 0.0, "physics": 0.0}
var _samples: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	OS.add_logger(errors)
	open()
	if died_on("main_menu"):
		for path in FONTS:
			own_letters(load(path) as FontFile)
	at("start")

func _exit_tree() -> void:
	close()
	OS.remove_logger(errors)

func open() -> void:
	if _file.load(save_path) == OK:
		last_stop = str(_file.get_value(HISTORY, "stop", ""))
		matches = _file.get_value(HISTORY, "matches", PackedStringArray())
		deaths = _file.get_value(HISTORY, "deaths", PackedStringArray())
		var was: Variant = _file.get_value(HISTORY, "died", {})
		died = was if was is Dictionary else {}
		was = _file.get_value(HISTORY, "cares", {})
		cares = was if was is Dictionary else {}
		if not _file.has_section_key(HISTORY, "died") and last_stop.contains(" in "):  # a build before 2.13.1 saw it
			died[page_of(last_stop.get_slice(" in ", 1).get_slice(" after ", 0))] = _version()
		if bool(_file.get_value(SECTION, "open", false)):
			just_died = true
			last_stop = "%s in %s" % [_file.get_value(SECTION, "version", "?"), _file.get_value(SECTION, "place", "?")]
			var before: PackedStringArray = _file.get_value(SECTION, "errors", PackedStringArray())
			if not before.is_empty():
				last_stop += " after " + before[0]
			var page := page_of(str(_file.get_value(SECTION, "place", "?")))
			if _file.has_section_key(HISTORY, "cares"):  # it died the way it was opened: more careful from now on
				cares[page] = [mini(care(page) + 1, BARE), RECIPES.get(page, 1)]
			died[page] = _version()
		for page: String in died:
			if not cares.has(page):
				cares[page] = [PLAIN, RECIPES.get(page, 1)]
	_store(true)

static func _version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))

## "opening main_menu" and "main_menu, first pictures" are both main_menu.
static func page_of(place: String) -> String:
	return place.trim_prefix("opening ").get_slice(",", 0)

## How carefully this page opens on this phone.
func care(page: String) -> int:
	if page == trying:
		return FULL
	if closes_on(page, RenderingServer.get_video_adapter_name()):
		return PLAIN
	var c: Array = cares.get(page, [FULL, 0])
	return int(c[0]) if int(c[1]) == int(RECIPES.get(page, 1)) else FULL

## True when the game once stopped by itself on this page, as it is drawn now.
func died_on(page: String) -> bool:
	return care(page) > FULL

func closes_on(page: String, gpu: String) -> bool:
	return not cares.has(page) and (CLOSES_ON.get(page, []) as Array).has(gpu)

## The page to open for `scene_path`: itself, unless the game closed on it.
func stand_in(scene_path: String) -> String:
	var page := scene_path.get_file().get_basename()
	return STAND_INS[page] if STAND_INS.has(page) and died_on(page) else scene_path

## A page got through its first pictures: one that was being tried is the usual one again.
func held(page: String) -> void:
	if page == trying:
		trying = ""
		cares[page] = [FULL, RECIPES.get(page, 1)]
		died.erase(page)

func keep(said: PackedStringArray) -> void:
	if not said.is_empty():
		deaths = said

## Letters the game's fonts lack (an emoji in a name) are left out instead of looked up in the phone's own
## fonts: one of the few things only RIOT's home did, and those files differ from phone to phone.
static func own_letters(font: FontFile) -> void:
	font.allow_system_fallback = false

func place() -> String:
	return _place

## Where the player is now. Written at once: the next moment may be the last.
func at(p_place: String) -> void:
	_place = p_place
	_store(true)

func close() -> void:
	_finish_match()
	_store(false)

func _store(is_open: bool) -> void:
	var where := _place
	if _stats != null:
		where += ", %d s in, %d MB" % [int(_age), int(OS.get_static_memory_usage() / 1048576.0)]
	_file.set_value(SECTION, "open", is_open)
	_file.set_value(SECTION, "version", _version())
	_file.set_value(SECTION, "place", where)
	_file.set_value(SECTION, "errors", errors.lines())
	_file.set_value(HISTORY, "stop", last_stop)
	_file.set_value(HISTORY, "matches", matches)
	_file.set_value(HISTORY, "died", died)
	_file.set_value(HISTORY, "cares", cares)
	_file.set_value(HISTORY, "deaths", deaths)
	_file.save(save_path)
	_since_write = 0.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_store(false)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_last_us = 0
		_store(true)

## A match begins on this screen.
func watch(session: MatchSession) -> void:
	_finish_match()
	_session = session
	_stats = RunStats.new()
	_age = 0.0
	_samples = 0
	for k: String in _sums:
		_sums[k] = 0.0
	_match = _name_of(session)
	at(_match)
	session.tree_exiting.connect(func() -> void:
		if _session == session:
			_finish_match()
			at("menu"))

static func _name_of(s: MatchSession) -> String:
	var parts: PackedStringArray = [str(s.settings.get("mode", "?"))]
	for key: String in ["arcade", "map", "track", "weather"]:
		var v := str(s.settings.get(key, ""))
		if not v.is_empty() and not v in parts:
			parts.append(v)
	if not s.is_host:
		parts.append("LAN guest")
	return " ".join(parts)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var delta := (now - _last_us) / 1000000.0 if _last_us > 0 else 0.0
	_last_us = now
	if _stats == null or get_tree().paused:
		return
	_age += delta
	_since_write += delta
	if _since_write >= WRITE_EVERY:
		_store(true)
	if _age < SETTLE:
		return
	_stats.add(delta)
	if _stats.frames % SAMPLE_EVERY == 0:
		var vp := get_viewport().get_viewport_rid()
		_sums.gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		_sums.draw += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		_sums.logic += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_sums.physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		_samples += 1

func _finish_match() -> void:
	if _stats != null and _stats.frames > 0:
		matches.insert(0, summary())
		matches = matches.slice(0, KEEP_MATCHES)
	_stats = null
	_session = null

## One line about the match so far.
func summary() -> String:
	var g := GraphicsSettings
	var n := maxf(1.0, _samples)
	return "%s: %d s, %d FPS, slowest 1%% %d FPS, %d stutters, worst %d ms, GPU %.1f, draw %.1f, slowest logic a second %.1f, slowest tick a second %.1f ms, %s at %.2f, eased %d, cap %d, memory %d MB, %d pipelines" % [
		_match, int(_stats.seconds), roundi(_stats.average_fps()), roundi(_stats.low_fps()), _stats.stutters, roundi(_stats.worst_ms()),
		_sums.gpu / n, _sums.draw / n, _sums.logic / n, _sums.physics / n, g.preset_name, g.adaptive_scale, g.relief, g.effective_fps_cap(),
		RunStats.process_mb(), g.pipelines_kept()]
