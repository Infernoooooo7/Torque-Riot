class_name RedlineWorldAhead
## Free Ride's next world, built on a thread of its own while you drive through this one (2.2). One at a
## time; whoever takes it owns it. What the builder hands to the engine still has to pass through the
## frame you are looking at, so it hands over one small piece per frame (breathe) and the drive stays smooth.
##
## Never stop the main thread to wait for the builder (2.2.2): the engine serves the builder between
## frames, so each would wait for the other and the game stands still for good. Wait frame by frame
## (`await finish(id)`, `await settle()`); a world nobody wants any more is left to run out by itself.

const PUMP_US := 9000  ## of a frame spent serving the builder while the player waits for it
const QUIT_MS := 4000  ## the longest the game takes to close for its sake

static var _job: Thread
static var _track: RedlineTrack  ## being built, or ready to be taken
static var _dropped: bool = false  ## nobody wants what is being built
static var _then: String = ""  ## the one to build once the builder is free
static var _then_time: String = RedlineTime.OWN
static var _worker: int = -1  ## the building thread's id
static var _gate := Semaphore.new()
static var _asking: bool = false  ## the builder waits for the next frame
static var _hurry: bool = false  ## somebody needs it now: no more waiting
static var assembler: Callable = Callable()  ## tests: builds on the thread instead of RedlineTrack.assemble

static func build(track_id: String, time: String = RedlineTime.OWN) -> void:
	if _track != null and not _dropped and str(_track.track_def.id) == track_id and _track.time == time:
		_then = ""
		return
	drop()
	if _job != null:
		_then = track_id
		_then_time = time
		return
	_start(track_id, time)

static func _start(track_id: String, time: String) -> void:
	_track = RedlineTrack.new()
	_track.time = time
	_track.track_def = Redline.track(track_id)
	_dropped = false
	if DisplayServer.get_name() == "headless" and not assembler.is_valid():  # tests: that renderer keeps its lists without locks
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
	if assembler.is_valid():
		assembler.call(t)
	else:
		t.assemble()
	_worker = -1

## Called all through the building of a world: waits for the next frame on the building thread, costs
## nothing anywhere else.
static func breathe() -> void:
	if _worker == -1 or _hurry or OS.get_thread_caller_id() != _worker:
		return
	_asking = true
	_gate.wait()

## The builder asks between its steps: is this still worth finishing?
static func given_up() -> bool:
	return _dropped and _worker != -1 and OS.get_thread_caller_id() == _worker

static func _on_frame() -> void:
	if _asking:
		_asking = false
		_gate.post()
	if _job != null and not _job.is_alive():
		_reap()

## The builder is through: its thread is closed, and what nobody wants goes.
static func _reap() -> void:
	_job.wait_to_finish()
	_job = null
	_asking = false
	while _gate.try_wait():
		pass
	if _dropped:
		_track.free()
		_track = null
		_dropped = false
		if not _then.is_empty():
			var next := _then
			_then = ""
			_start(next, _then_time)

## Nothing is being built.
static func idle() -> bool:
	return _job == null

static func ready() -> bool:
	return _track != null and not _dropped and (_job == null or not _job.is_alive())

static func is_for(track_id: String) -> bool:
	return _track != null and not _dropped and str(_track.track_def.id) == track_id

static func _rush() -> void:
	_hurry = true
	_gate.post()  # it may be waiting, or just about to

## The player waits for this world: all speed, frame by frame, until it is ready (or isn't coming).
static func finish(track_id: String) -> void:
	if not is_for(track_id):
		await settle()
		return
	while _job != null and is_for(track_id):
		await _serve()

## Until nothing is being built any more: before anything else builds a world of its own.
static func settle() -> void:
	if _job != null and not _dropped:
		drop()
	_then = ""
	while _job != null:
		await _serve()

static func _serve() -> void:
	if not _hurry:
		_rush()
	var until := Time.get_ticks_usec() + PUMP_US
	while _job.is_alive() and Time.get_ticks_usec() < until:
		RenderingServer.force_sync()
		OS.delay_usec(100)
	await (Engine.get_main_loop() as SceneTree).process_frame

## The world when it is ready; null when another one (or none) was built, or it isn't finished: then it
## is given up, and the caller builds its own.
static func take(track_id: String) -> RedlineTrack:
	if not is_for(track_id):
		return null
	if not ready():
		drop()
		return null
	if _job != null:
		_reap()
	var t := _track
	_track = null
	return t

## Nobody wants it any more. Never waits.
static func drop() -> void:
	_then = ""
	if _track == null:
		return
	if _job == null:
		_track.free()
		_track = null
		return
	_dropped = true
	_rush()

## The game closes: the builder's thread may not outlive the engine.
static func close() -> void:
	drop()
	var until := Time.get_ticks_msec() + QUIT_MS
	while _job != null and _job.is_alive() and Time.get_ticks_msec() < until:
		RenderingServer.force_sync()
		OS.delay_msec(1)
	if _job != null and not _job.is_alive():
		_reap()
