class_name MusicPlayer
extends Node
## Plays the soundtrack: a random track from a pool, faded into the next one when it ends. Files load in
## the background, so no page or start line waits for music.

signal track_started(id: String, title: String)

const LIBRARY: MusicLibrary = preload("res://data/music.tres")
const SILENT_DB := -60.0

var pool: String = ""  ## "" = silence
var track: String = ""  ## playing, or loading to play
var _heard: Array[String] = []
var _players: Array[AudioStreamPlayer] = []
var _now: int = 0
var _loading: String = ""
var _tweens: Array[Tween] = [null, null]
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Audio.ensure_buses()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.name = "Deck%d" % i
		p.bus = &"Music"
		p.volume_db = SILENT_DB
		add_child(p)
		_players.append(p)

## Draws a track from `p_pool`. A pool that is already playing keeps its track, unless `fresh`.
func play_pool(p_pool: String, fresh: bool = false) -> void:
	if p_pool == pool and not fresh:
		return
	pool = p_pool
	next()

func next() -> void:
	track = draw(pool)
	_loading = MusicLibrary.DIR + track + ".ogg"
	ResourceLoader.load_threaded_request(_loading)

## A random track that was not heard lately.
func draw(p_pool: String) -> String:
	var all: Array = LIBRARY.pools[p_pool]
	var left := all.filter(func(id: String) -> bool: return not _heard.has(id))
	while left.is_empty():
		_heard.pop_front()
		left = all.filter(func(id: String) -> bool: return not _heard.has(id))
	var id: String = left[_rng.randi_range(0, left.size() - 1)]
	_heard.append(id)
	if _heard.size() > LIBRARY.remember:
		_heard.pop_front()
	return id

func stop() -> void:
	pool = ""
	track = ""
	_loading = ""
	for i in 2:
		_fade(i, SILENT_DB, true)

func calm() -> void:
	if not pool.is_empty():
		_fade(_now, _level() + LIBRARY.calm_db)

## 0..1: how hard the end of a round presses.
func push(k: float) -> void:
	for p in _players:
		p.pitch_scale = 1.0 + LIBRARY.push_pitch * k

func playing() -> bool:
	return not track.is_empty() and _loading.is_empty() and _players[_now].playing

func _level() -> float:
	return LIBRARY.menu_db if pool.begins_with("menu") else LIBRARY.match_db

func _fade(i: int, db: float, then_stop: bool = false) -> void:
	if _tweens[i] != null:
		_tweens[i].kill()
	var t := create_tween()
	t.tween_property(_players[i], "volume_db", db, LIBRARY.fade_s)
	if then_stop:
		t.tween_callback(_players[i].stop)
	_tweens[i] = t

func _process(_delta: float) -> void:
	if not _loading.is_empty():
		var state := ResourceLoader.load_threaded_get_status(_loading)
		if state == ResourceLoader.THREAD_LOAD_LOADED:
			_start(ResourceLoader.load_threaded_get(_loading) as AudioStream)
		elif state != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_loading = ""
		return
	var p := _players[_now]
	if pool.is_empty() or p.stream == null:
		return
	if not p.playing or p.stream.get_length() - p.get_playback_position() < LIBRARY.fade_s:
		next()

func _start(stream: AudioStream) -> void:
	_loading = ""
	_fade(_now, SILENT_DB, true)
	_now = 1 - _now
	var p := _players[_now]
	p.stream = stream
	p.volume_db = SILENT_DB * 0.5
	p.pitch_scale = _players[1 - _now].pitch_scale
	p.play()
	_fade(_now, _level())
	track_started.emit(track, str(LIBRARY.titles[track]))
