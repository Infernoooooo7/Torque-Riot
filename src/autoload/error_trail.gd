class_name ErrorTrail
extends Logger
## The first errors of this run, each once with how often it came (2.2.3). Any thread may report one.

const KEEP := 5
const MAX_TEXT := 140

var _lock := Mutex.new()
var _order: PackedStringArray = []
var _times: Dictionary = {}

func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
	if type != ERROR_TYPE_WARNING:
		note(file, line, rationale if not rationale.is_empty() else code)

func note(file: String, line: int, text: String) -> void:
	var key := "%s:%d %s" % [file.get_file(), line, text.replace("\n", " ").left(MAX_TEXT)]
	_lock.lock()
	if _times.has(key):
		_times[key] += 1
	elif _order.size() < KEEP:
		_times[key] = 1
		_order.append(key)
	_lock.unlock()

func lines() -> PackedStringArray:
	var out: PackedStringArray = []
	_lock.lock()
	for key in _order:
		var at := key.find(" ")
		out.append("%s x%d%s" % [key.left(at), _times[key], key.substr(at)])
	_lock.unlock()
	return out
