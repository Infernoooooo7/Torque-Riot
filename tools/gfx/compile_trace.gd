extends Logger
## Names the line of script behind every shader the engine finds no file for (needs --verbose).
## tools/robot/robot.gd --trace

const MISS := "Shader cache miss for "

var _found: PackedStringArray = []
var _lock := Mutex.new()  # the engine may report from any thread

func _log_message(message: String, _error: bool) -> void:
	if not message.contains(MISS):
		return
	var at: PackedStringArray = []
	for trace: ScriptBacktrace in Engine.capture_script_backtraces():
		for i in trace.get_frame_count():
			at.append("%s:%d" % [trace.get_frame_file(i).trim_prefix("res://"), trace.get_frame_line(i)])
	_lock.lock()
	_found.append("%s <- %s" % [message.get_slice(MISS, 1).strip_edges().get_slice("/", 0), " <- ".join(at.slice(1)) if at.size() > 1 else "the engine itself"])
	_lock.unlock()

## What has come up since the last call.
func take() -> PackedStringArray:
	_lock.lock()
	var out := _found.duplicate()
	_found.clear()
	_lock.unlock()
	return out
