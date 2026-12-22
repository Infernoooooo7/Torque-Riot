class_name SoundCache
extends RefCounted
## Synthesised clips by name, shared by the main thread and the background warm-up (2.0.1). Two threads
## may build the same clip at once; the later one wins and both are good.

var _clips: Dictionary = {}
var _lock := Mutex.new()

func has(key: Variant) -> bool:
	_lock.lock()
	var yes := _clips.has(key)
	_lock.unlock()
	return yes

func at(key: Variant) -> AudioStreamWAV:
	_lock.lock()
	var clip: AudioStreamWAV = _clips.get(key)
	_lock.unlock()
	return clip

func put(key: Variant, clip: AudioStreamWAV) -> void:
	_lock.lock()
	_clips[key] = clip
	_lock.unlock()

func clear() -> void:
	_lock.lock()
	_clips.clear()
	_lock.unlock()
