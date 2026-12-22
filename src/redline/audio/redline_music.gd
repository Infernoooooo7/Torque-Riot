class_name RedlineMusic
extends AudioStreamPlayer
## Plays RedlineScore: four layers locked together, cross-faded by what is happening. Cruising is drums,
## bass and chords; someone close adds the chase; burning nitro adds the stabs; the last lap adds the
## lead. On the Music bus, so the player's volume and ducking apply. Starts by itself when built.

const SILENT_DB := -60.0
const START_AT := 0.02

var tuning: RedlineShowTuning
var gains := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])  ## in RedlineScore.LAYERS order
var targets := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _sync: AudioStreamSynchronized

## Ask for the layers (menus may call this early: the first build takes a few seconds in the background).
static func request() -> void:
	for layer in RedlineScore.LAYERS:
		RedlineSoundBank.ask("music/" + layer, RedlineScore.build.bind(layer))

func setup(p_tuning: RedlineShowTuning) -> void:
	name = "RedlineMusic"
	tuning = p_tuning
	bus = &"Music"
	volume_db = tuning.music_db
	request()

func ready_to_play() -> bool:
	return _sync != null

func _collect() -> void:
	for layer in RedlineScore.LAYERS:
		if RedlineSoundBank.clip("music/" + layer) == null:
			return
	_sync = AudioStreamSynchronized.new()
	_sync.stream_count = RedlineScore.LAYERS.size()
	for i in RedlineScore.LAYERS.size():
		_sync.set_sync_stream(i, RedlineSoundBank.clip("music/" + RedlineScore.LAYERS[i]))
		_sync.set_sync_stream_volume(i, SILENT_DB)
	stream = _sync

## What each layer should play at, 0..1. `rival` = s to the nearest car (INF alone), `nitro` 0..1.
static func mix_for(racing: bool, rival: float, nitro: float, final_lap: bool, finished: bool, t: RedlineShowTuning, out: PackedFloat32Array) -> void:
	out[0] = 1.0 if racing else 0.7
	out[1] = 0.0
	out[2] = 0.0
	out[3] = 0.0
	if finished:
		out[0] = 0.6
		return
	if not racing:
		return
	var close := clampf(1.0 - (rival - t.chase_gap_s) / t.chase_gap_s, 0.0, 1.0) if rival < INF else 0.0
	out[1] = maxf(0.25 + 0.75 * close, 0.85 if final_lap else 0.0)
	out[2] = nitro
	out[3] = 1.0 if final_lap else 0.0

func tick(delta: float) -> void:
	if _sync == null:
		_collect()
		return
	var any := false
	for i in gains.size():
		var g := move_toward(gains[i], targets[i], tuning.music_fade * delta)
		if g != gains[i]:
			gains[i] = g
			_sync.set_sync_stream_volume(i, linear_to_db(maxf(g, 0.001)) if g > START_AT else SILENT_DB)
		any = any or g > START_AT or targets[i] > 0.0
	if any and not playing:
		play()
	elif not any and playing:
		stop()
