class_name ErrorCapture
extends Logger
## Records engine/script errors so the runner can fail the test that caused them.

var _mutex := Mutex.new()
var _errors: PackedStringArray = []

func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_WARNING:
		return
	var text := rationale if not rationale.is_empty() else code
	_mutex.lock()
	_errors.append("%s (%s:%d %s)" % [text, file.get_file(), line, function])
	_mutex.unlock()

func take() -> PackedStringArray:
	_mutex.lock()
	var out := _errors.duplicate()
	_errors.clear()
	_mutex.unlock()
	return out
