class_name ExitReason
extends RefCounted
## Why Android says the game died (2.13.1). A native crash leaves nothing in the game's own files; Android
## keeps the reason (API 30) and the crashed thread's stack (API 31) for the app itself to read. Shown in
## Settings > Copy phone report; nothing is sent anywhere. File names only, never the phone's paths.

const SIGNALED := 2
const LOW_MEMORY := 3
const CRASH := 4
const CRASH_NATIVE := 5
const ANR := 6
const INIT_FAILURE := 7
const TOO_MUCH := 9
## android.app.ApplicationExitInfo.REASON_* that mean the game died on its own, in words.
const DEATHS := {SIGNALED: "killed by a signal", LOW_MEMORY: "the phone ran out of memory", CRASH: "crash in the app's Java code",
	CRASH_NATIVE: "crash in the phone's native code", ANR: "stopped answering", INIT_FAILURE: "could not start",
	TOO_MUCH: "used too much of the phone"}
const LOOK_BACK := 12  ## of Android's records
const KEEP := 3  ## deaths in the report
const FRAMES := 14  ## of the crashed stack
const TRACE_MAX := 8 << 20  ## bytes

static func is_death(reason: int) -> bool:
	return DEATHS.has(reason)

static func describe(reason: int, description: String, when_ms: int, trace: PackedByteArray = PackedByteArray()) -> String:
	var parts: PackedStringArray = [DEATHS.get(reason, "reason %d" % reason)]
	if when_ms > 0:
		parts.append(Time.get_datetime_string_from_unix_time(when_ms / 1000, true) + " UTC")
	if not description.is_empty():
		parts.append(description)
	if reason == CRASH_NATIVE and not trace.is_empty():
		var t := tombstone(trace)
		for key: String in ["signal", "abort"]:
			if not str(t[key]).is_empty():
				parts.append(t[key])
		parts.append("on %s: %s" % [t["thread"], " < ".join(PackedStringArray(t["frames"]))])
	return ", ".join(parts)

## The last deaths, newest first. Empty off Android or where it can't be read.
static func read() -> PackedStringArray:
	var out := PackedStringArray()
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return out
	var activity: Object = Engine.get_singleton("AndroidRuntime").call("getActivity")
	if activity == null:
		return out
	var am: Variant = activity.call("getSystemService", "activity")
	if not am is Object or not (am as Object).call("has_java_method", "getHistoricalProcessExitReasons"):
		return out  # API 29 and older
	var list: Variant = (am as Object).call("getHistoricalProcessExitReasons", activity.call("getPackageName"), 0, LOOK_BACK)
	return of_records(list) if list is Object else out

## Never `list.call("get", i)`: Godot's own Object.get answers first, with nothing, and the report stayed empty (2.13.1-2.15.0).
static func of_records(list: Object) -> PackedStringArray:
	var out := PackedStringArray()
	var others := PackedStringArray()
	var records: Variant = list.call("toArray")
	if not records is Array:
		return PackedStringArray(["its list of records can't be read"])
	for info: Variant in records:
		if not info is Object:
			continue
		var o: Object = info
		var reason := int(o.call("getReason"))
		if not is_death(reason):
			others.append(str(reason))
			continue
		var words: Variant = o.call("getDescription")
		var trace := _trace(o) if reason == CRASH_NATIVE else PackedByteArray()
		out.append(describe(reason, str(words) if words is String else "", int(o.call("getTimestamp")), trace))
		if out.size() >= KEEP:
			break
	if out.is_empty():
		out.append("no crash on record (reasons %s)" % ", ".join(others))
	return out

static func _trace(info: Object) -> PackedByteArray:
	var stream: Variant = info.call("getTraceInputStream")
	if not stream is Object:
		return PackedByteArray()
	var s: Object = stream
	var got: Variant = s.call("readNBytes", TRACE_MAX) if s.call("has_java_method", "readNBytes") else null
	s.call("close")
	return got if got is PackedByteArray else PackedByteArray()

# ---------------------------------------------------------------- Android's tombstone (protobuf)

## {"signal", "abort", "thread", "frames"} of the thread that crashed.
static func tombstone(b: PackedByteArray) -> Dictionary:
	var out := {"signal": "", "abort": "", "thread": "?", "frames": []}
	var tid := -1
	var threads: Array[PackedByteArray] = []
	for f: Array in _fields(b):
		match int(f[0]):
			6:
				tid = f[1] if f[1] is int else -1
			10:
				var s := _message(f[1])
				out["signal"] = ("%s %s" % [_words(s.get(2)), _words(s.get(4))]).strip_edges()
			14:
				out["abort"] = _words(f[1])
			16:
				if f[1] is PackedByteArray:
					threads.append(f[1])
	for entry in threads:
		var pair := _message(entry)
		if not pair.get(1) is int or int(pair[1]) != tid or not pair.get(2) is PackedByteArray:
			continue
		for f: Array in _fields(pair[2]):
			if int(f[0]) == 2:
				out["thread"] = _words(f[1])
			elif int(f[0]) == 4 and (out["frames"] as Array).size() < FRAMES:
				(out["frames"] as Array).append(_frame(_message(f[1])))
	return out

static func _frame(m: Dictionary) -> String:
	var lib := _words(m.get(6)).get_file().get_slice("!", _words(m.get(6)).get_file().get_slice_count("!") - 1)
	var pc: Variant = m.get(1)
	return ("%s+0x%x %s" % [lib, pc if pc is int else 0, _words(m.get(4))]).strip_edges()

static func _words(x: Variant) -> String:
	return (x as PackedByteArray).get_string_from_utf8() if x is PackedByteArray else ""

## Field number -> its last value.
static func _message(x: Variant) -> Dictionary:
	var out := {}
	if x is PackedByteArray:
		for f: Array in _fields(x):
			out[f[0]] = f[1]
	return out

## [[field, int or bytes], ...] as far as the bytes make sense.
static func _fields(b: PackedByteArray) -> Array:
	var out := []
	var at := 0
	while at < b.size():
		var key := _varint(b, at)
		if key[1] < 0:
			break
		at = key[1]
		match key[0] & 7:
			0:
				var v := _varint(b, at)
				if v[1] < 0:
					break
				out.append([key[0] >> 3, v[0]])
				at = v[1]
			1:
				at += 8
			2:
				var n := _varint(b, at)
				if n[1] < 0 or n[0] < 0 or n[1] + n[0] > b.size():
					break
				out.append([key[0] >> 3, b.slice(n[1], n[1] + n[0])])
				at = n[1] + n[0]
			5:
				at += 4
			_:
				break
	return out

## [value, where the next byte is]; next = -1 when the bytes run out.
static func _varint(b: PackedByteArray, at: int) -> PackedInt64Array:
	var v := 0
	for i in 10:
		if at + i >= b.size():
			break
		v |= (b[at + i] & 127) << (7 * i)
		if b[at + i] < 128:
			return PackedInt64Array([v, at + i + 1])
	return PackedInt64Array([0, -1])
