class_name RedlineSoundBank
## REDLINE's synthesised clips, made on worker threads and kept for the session. Ask early (loading, the
## fly-by), play when ready: nothing is generated on the main thread, so no race ever hitches for a sound.
## Main thread only, except the builders themselves (pure functions of their arguments).

class Job:
	extends RefCounted
	var make: Callable
	var task: int = -1
	var out: AudioStreamWAV
	var dropped: bool = false  ## set on the main thread: not worth making any more

	func run() -> void:
		if dropped:
			return
		out = make.call()

static var _clips: Dictionary = {}  ## key -> AudioStreamWAV
static var _jobs: Dictionary = {}  ## key -> Job

static func ask(key: String, make: Callable) -> void:
	if _clips.has(key) or _jobs.has(key):
		return
	var j := Job.new()
	j.make = make
	j.task = WorkerThreadPool.add_task(j.run, false, "REDLINE sound " + key)
	_jobs[key] = j

## The clip, or null while it is still being made.
static func clip(key: String) -> AudioStreamWAV:
	if _clips.has(key):
		return _clips[key]
	var j: Job = _jobs.get(key)
	if j != null and WorkerThreadPool.is_task_completed(j.task):
		return _collect(key, j)
	return null

static func _collect(key: String, j: Job) -> AudioStreamWAV:
	WorkerThreadPool.wait_for_task_completion(j.task)
	_jobs.erase(key)
	_clips[key] = j.out
	return j.out

static func pending() -> int:
	return _jobs.size()

## The game closes: what isn't begun is skipped, and every job is collected, as the engine asks of its worker tasks.
static func close() -> void:
	for key: String in _jobs:
		(_jobs[key] as Job).dropped = true
	for key: String in _jobs.keys():
		var j: Job = _jobs[key]
		WorkerThreadPool.wait_for_task_completion(j.task)
		if j.out != null:
			_clips[key] = j.out
	_jobs.clear()

## Block until everything asked for is there (tests, benchmarks).
static func finish_all() -> void:
	for key: String in _jobs.keys():
		_collect(key, _jobs[key])
