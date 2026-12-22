extends Node
## Autoload "Audio": bus layout (SPEC §9) and ducking. Sounds arrive in M5; the mix rules live here now.

const BUSES: PackedStringArray = ["Music", "SFX", "UI", "Announcer", "Ambience"]
## Buses lowered when a smash ducks the mix (the announcer/UI stay clear).
const DUCKED: PackedStringArray = ["Music", "Ambience", "SFX"]

signal caption(text: String)  ## announcer lines are text callouts (SPEC §9); HUD shows them

var _duck_tween: Tween
var last_announcement: String = ""
var last_sfx: String = ""
var recent_sfx: Array[String] = []  ## last few clips played (layered-sound tests)
const RECENT_KEEP := 12
## 0 = calm, 1 = final 30 s (SPEC §9: music intensifies). Drives the music layer.
var music_intensity: float = 0.0

const SFX_POOL := 12
const PITCH_JITTER := 0.08  ## ±8% random pitch per play
const MUFFLE_HZ := 3500.0  ## low-pass corner reached at max distance (1.0.4)
const MUFFLE_DB := -24.0
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _next3d: int = 0
var _next2d: int = 0
var _music: AudioStreamPlayer
var _music_gen: AudioStreamGeneratorPlayback
var _music_t: float = 0.0
var _rng := RandomNumberGenerator.new()
var duck_db: float = 0.0  ## current extra attenuation on ducked buses
var user_db: Dictionary = {}  ## bus name -> player volume in dB (Settings > Audio)

var menu_music_on: bool = false  ## the menus want their music (a match turns it off)
const MENU_MUSIC_DB := -9.0
const MENU_FADE := 0.8  ## s cross-fade in/out
const SILENT_DB := -60.0
var _menu_player: AudioStreamPlayer
var _menu_task: int = -1
var _menu_built: AudioStreamWAV
var _menu_tween: Tween

## Menu music on/off with a fade. The loop is synthesised once on a worker thread (no menu hitch).
func menu_music(on: bool) -> void:
	if on == menu_music_on:
		return
	menu_music_on = on
	if _menu_player == null:
		_menu_player = AudioStreamPlayer.new()
		_menu_player.bus = "Music"
		_menu_player.volume_db = SILENT_DB
		add_child(_menu_player)
	if on and _menu_built == null and _menu_task == -1:
		_menu_task = WorkerThreadPool.add_task(func() -> void: _menu_built = SfxSynth.build_menu_music())
	_apply_menu_music()

func _apply_menu_music() -> void:
	if _menu_player == null or _menu_built == null:
		return
	if _menu_player.stream != _menu_built:
		_menu_player.stream = _menu_built
	if _menu_tween != null:
		_menu_tween.kill()
	_menu_tween = create_tween()
	if menu_music_on:
		if not _menu_player.playing:
			_menu_player.play()
		_menu_tween.tween_property(_menu_player, "volume_db", MENU_MUSIC_DB, MENU_FADE)
	else:
		_menu_tween.tween_property(_menu_player, "volume_db", SILENT_DB, MENU_FADE)
		_menu_tween.tween_callback(_menu_player.stop)

var sfx_warm: bool = false  ## every synthesised clip is built (no first-use hitch mid-match)

var warm_thread: int = -1  ## the thread that built the clips (tests: never the main one)
var _warm_task: int = -1
var _warm_again: bool = false  ## asked while running: go round once more
var _stop_warming: bool = false

## Build every synthesised clip ahead of use on a worker thread: none is made mid-fight, and the menu
## doesn't stutter while they are (2.0.1: it used to build one per frame, 25 ms and more each).
func warm_sfx() -> void:
	sfx_warm = false
	if _warm_task != -1:
		_warm_again = true
		return
	var steps: Array[Callable] = []
	for n in SfxSynth.NAMES:
		steps.append(SfxSynth.get_stream.bind(n))
	steps.append(SfxSynth.lets_go)
	steps.append_array(EngineSound.warm_steps() + TyreSound.warm_steps() + CrowdSound.warm_steps())  # 1.0.12, 1.0.13
	_warm_task = WorkerThreadPool.add_task(func() -> void:
		warm_thread = OS.get_thread_caller_id()
		for step in steps:
			if _stop_warming:
				return
			step.call()
		_warmed.call_deferred())

func _warmed() -> void:
	WorkerThreadPool.wait_for_task_completion(_warm_task)
	_warm_task = -1
	if _warm_again:
		_warm_again = false
		warm_sfx()
		return
	sfx_warm = true

func _exit_tree() -> void:
	_stop_warming = true
	if _warm_task != -1:
		WorkerThreadPool.wait_for_task_completion(_warm_task)
		_warm_task = -1

func _ready() -> void:
	ensure_buses()
	warm_sfx.call_deferred()
	for i in SFX_POOL:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		p3.unit_size = 8.0
		p3.max_distance = 80.0
		p3.attenuation_filter_cutoff_hz = MUFFLE_HZ  # 1.0.4: far sounds lose their highs (air absorbs them)
		p3.attenuation_filter_db = MUFFLE_DB
		add_child(p3)
		_pool3d.append(p3)
		var p2 := AudioStreamPlayer.new()
		p2.bus = "UI"
		add_child(p2)
		_pool2d.append(p2)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	var g := AudioStreamGenerator.new()
	g.mix_rate = 22050.0
	g.buffer_length = 0.2
	_music.stream = g
	add_child(_music)

## Positional one-shot with a little random pitch (SPEC §9). `at` = world position.
func play_at(sfx_name: String, at: Vector3, volume_db: float = 0.0) -> AudioStreamPlayer3D:
	var p := _pool3d[_next3d]
	_next3d = (_next3d + 1) % _pool3d.size()
	p.stream = SfxSynth.get_stream(sfx_name)
	p.pitch_scale = 1.0 + _rng.randf_range(-PITCH_JITTER, PITCH_JITTER)
	p.volume_db = volume_db
	p.global_position = at
	p.play()
	last_sfx = sfx_name
	recent_sfx.append(sfx_name)
	if recent_sfx.size() > RECENT_KEEP:
		recent_sfx.pop_front()
	return p

## Non-positional one-shot (UI, announcer stingers).
func play_ui(sfx_name: String) -> void:
	var p := _pool2d[_next2d]
	_next2d = (_next2d + 1) % _pool2d.size()
	p.stream = SfxSynth.get_stream(sfx_name)
	p.play()
	last_sfx = sfx_name

## Non-positional one-shot of a given stream (Garage previews).
func play_ui_stream(stream: AudioStream) -> void:
	var p := _pool2d[_next2d]
	_next2d = (_next2d + 1) % _pool2d.size()
	p.stream = stream
	p.play()

## Match music: a pulsing bass/kick loop whose tempo and drive rise in the last 30 s.
func set_round_time_left(seconds: float) -> void:
	music_intensity = clampf(1.0 - (seconds - 0.0) / 30.0, 0.0, 1.0) if seconds <= 30.0 else 0.0
	if not _music.playing and DisplayServer.get_name() != "headless":
		_music.play()
		_music_gen = _music.get_stream_playback() as AudioStreamGeneratorPlayback

var _ambience: AudioStreamPlayer

## Meme car shout. The player can swap in their own file (Garage); it is copied here.
const CUSTOM_LETS_GO := "user://custom_lets_go"
const CUSTOM_EXTS: PackedStringArray = ["ogg", "mp3", "wav"]
var custom_lets_go: AudioStream

func lets_go_stream() -> AudioStream:
	if custom_lets_go == null:
		reload_custom_lets_go()
	return custom_lets_go if custom_lets_go != null else SfxSynth.lets_go()

func play_lets_go(at: Vector3) -> void:
	var p := _pool3d[_next3d]
	_next3d = (_next3d + 1) % _pool3d.size()
	p.stream = lets_go_stream()
	p.pitch_scale = 1.0
	p.volume_db = LETS_GO_DB
	p.global_position = at
	p.play()
	last_sfx = "lets_go"

const LETS_GO_DB := 4.0

## Copy a player-picked sound file in as the custom shout; "" clears it. Returns OK or an error.
func set_custom_lets_go(source_path: String) -> Error:
	for ext in CUSTOM_EXTS:
		DirAccess.remove_absolute("%s.%s" % [CUSTOM_LETS_GO, ext])
	custom_lets_go = null
	if source_path.is_empty():
		return OK
	var ext := source_path.get_extension().to_lower()
	if not CUSTOM_EXTS.has(ext):
		return ERR_FILE_UNRECOGNIZED
	var err := DirAccess.copy_absolute(source_path, "%s.%s" % [CUSTOM_LETS_GO, ext])
	if err != OK:
		return err
	reload_custom_lets_go()
	return OK if custom_lets_go != null else ERR_FILE_CORRUPT

func reload_custom_lets_go() -> void:
	custom_lets_go = null
	for ext in CUSTOM_EXTS:
		var path := "%s.%s" % [CUSTOM_LETS_GO, ext]
		if not FileAccess.file_exists(path):
			continue
		match ext:
			"ogg":
				custom_lets_go = AudioStreamOggVorbis.load_from_file(path)
			"mp3":
				custom_lets_go = AudioStreamMP3.load_from_file(path)
			"wav":
				custom_lets_go = AudioStreamWAV.load_from_file(path)
		if custom_lets_go != null:
			return

func has_custom_lets_go() -> bool:
	return lets_go_stream() != SfxSynth.lets_go()

## Rain + harbor loop on the Ambience bus (started by the dressed yard).
func play_ambience(stream: AudioStream = null) -> void:
	if _ambience == null:
		_ambience = AudioStreamPlayer.new()
		_ambience.bus = "Ambience"
		_ambience.volume_db = AMBIENCE_DB
		add_child(_ambience)
	var want := stream if stream != null else SfxSynth.ambience()  # each map brings its own loop
	if _ambience.stream != want:
		_ambience.stream = want
		_ambience.play()
	elif not _ambience.playing:
		_ambience.play()

func ambience_playing() -> bool:
	return _ambience != null and _ambience.playing

const AMBIENCE_DB := -14.0

func stop_music() -> void:
	_music.stop()
	_music_gen = null

func _process(_delta: float) -> void:
	if _menu_task != -1 and WorkerThreadPool.is_task_completed(_menu_task):
		WorkerThreadPool.wait_for_task_completion(_menu_task)
		_menu_task = -1
		_apply_menu_music()
	if _music_gen == null:
		return
	var bpm := lerpf(100.0, 132.0, music_intensity)
	var beat := 60.0 / bpm
	for i in _music_gen.get_frames_available():
		_music_t += 1.0 / 22050.0
		var b := fmod(_music_t, beat) / beat
		var kick := sin(TAU * 55.0 * _music_t * (1.0 + (1.0 - b) * 2.0)) * exp(-b * 18.0)
		var bass := sin(TAU * (41.2 if fmod(_music_t, beat * 4.0) < beat * 2.0 else 49.0) * _music_t) * (0.25 + 0.2 * music_intensity)
		var hat := _rng.randf_range(-1, 1) * exp(-fmod(b * 2.0, 1.0) * 40.0) * 0.1 * music_intensity
		var v := (kick * 0.5 + bass + hat) * 0.35
		_music_gen.push_frame(Vector2(v, v))

static func ensure_buses() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, b)
			AudioServer.set_bus_send(idx, "Master")

## Announcer callout: text caption now; a sound per `id` can be added in M5/M6 if licensed.
func announce(id: String, text: String) -> void:
	last_announcement = id
	caption.emit(text)

## Lower music/ambience/SFX by `db` (negative) and recover over `ms`.
func duck(db: float, ms: float) -> void:
	if _duck_tween != null:
		_duck_tween.kill()
	_set_duck(db)
	_duck_tween = create_tween()
	_duck_tween.tween_method(_set_duck, db, 0.0, ms / 1000.0).set_ease(Tween.EASE_IN)

func _set_duck(db: float) -> void:
	duck_db = db
	for b in DUCKED:
		_apply_bus(b)

## Player volume for a bus, 0..1 linear (0 mutes). Combined with ducking.
func set_user_volume(bus: String, linear: float) -> void:
	ensure_buses()
	user_db[bus] = linear_to_db(clampf(linear, 0.0, 1.0))
	_apply_bus(bus)

func _apply_bus(bus: String) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx == -1:
		return
	var vol: float = user_db.get(bus, 0.0)
	if DUCKED.has(bus):
		vol += duck_db
	AudioServer.set_bus_volume_db(idx, vol)
	AudioServer.set_bus_mute(idx, is_inf(vol) and vol < 0.0)
