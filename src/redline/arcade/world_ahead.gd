class_name RedlineWorldAhead
## Free Ride's next world, built on a thread of its own while you drive through this one (2.2). One at a
## time; whoever takes it owns it. What the builder hands to the engine still has to pass through the
## frame you are looking at, so it hands over one small piece per frame (breathe) and the drive stays smooth.

static var _job: Thread
static var _track: RedlineTrack
static var _worker: int = -1  ## the building thread's id
static var _gate := Semaphore.new()
static var _asking: bool = false  ## the builder waits for the next frame
static var _hurry: bool = false  ## somebody needs it now: no more waiting

static func build(track_id: String) -> void:
	if _track != null and str(_track.track_def.id) == track_id:
		return
	drop()
	_track = RedlineTrack.new()
	_track.track_def = Redline.track(track_id)
	if DisplayServer.get_name() == "headless":  # tests: that renderer keeps its lists without locks
		_track.assemble()
		return
	_hurry = false
	var tree := Engine.get_main_loop() as SceneTree
	if not tree.process_frame.is_connected(_on_frame):
		tree.process_frame.connect(_on_frame)
	_job = Thread.new()
	_job.start(_work.bind(_track), Thread.PRIORITY_LOW)

static func _work(t: RedlineTrack) -> void:
	_worker = OS.get_thread_caller_id()
	t.assemble()
	_worker = -1

## Called all through the building of a world: waits for the next frame on the building thread, costs
## nothing anywhere else.
static func breathe() -> void:
	if _worker == -1 or _hurry or OS.get_thread_caller_id() != _worker:
		return
	_asking = true
	_gate.wait()

static func _on_frame() -> void:
	if _asking:
		_asking = false
		_gate.post()

static func ready() -> bool:
	return _track != null and (_job == null or not _job.is_alive())

## The world, waiting for the last of it if need be; null when another one (or none) was being built.
static func take(track_id: String) -> RedlineTrack:
	if _track == null or str(_track.track_def.id) != track_id:
		return null
	_join()
	var t := _track
	_track = null
	return t

static func drop() -> void:
	_join()
	if _track != null:
		_track.free()
	_track = null

static func _join() -> void:
	if _job != null:
		_hurry = true
		_gate.post()  # it may be waiting, or just about to
		_job.wait_to_finish()
		while _gate.try_wait():
			pass
	_asking = false
	_job = null
