class_name RunStats
extends RefCounted
## How smoothly a match ran (2.2.3): counts frames by length, so an hour costs no more memory than a second.

const STUTTER_MS := 50.0  ## a frame this long is seen as a jerk
const BUCKETS := 400  ## of BUCKET_MS each; the last takes everything longer
const BUCKET_MS := 0.5
const LOW_SHARE := 0.01

var seconds: float = 0.0
var frames: int = 0
var stutters: int = 0
var _worst: float = 0.0
var _count: PackedInt32Array = []

func _init() -> void:
	_count.resize(BUCKETS)

func add(delta: float) -> void:
	var ms := delta * 1000.0
	seconds += delta
	frames += 1
	_worst = maxf(_worst, ms)
	if ms > STUTTER_MS:
		stutters += 1
	_count[clampi(int(ms / BUCKET_MS), 0, BUCKETS - 1)] += 1

func average_fps() -> float:
	return frames / seconds if seconds > 0.0 else 0.0

## The frame rate during the slowest hundredth of the frames.
func low_fps() -> float:
	if frames == 0:
		return 0.0
	var left := maxi(1, int(frames * LOW_SHARE))
	var i := BUCKETS
	while left > 0 and i > 0:
		i -= 1
		left -= _count[i]
	return 1000.0 / ((i + 0.5) * BUCKET_MS)

func worst_ms() -> float:
	return _worst

## Pipelines the engine has built since the game started, by what asked for them. "draw" ones hold the picture up.
const BUILT := {"2d": Performance.PIPELINE_COMPILATIONS_CANVAS, "mesh": Performance.PIPELINE_COMPILATIONS_MESH,
	"surface": Performance.PIPELINE_COMPILATIONS_SURFACE, "draw": Performance.PIPELINE_COMPILATIONS_DRAW,
	"special": Performance.PIPELINE_COMPILATIONS_SPECIALIZATION}

static func pipelines() -> int:
	var n := 0
	for m: int in BUILT.values():
		n += int(Performance.get_monitor(m))
	return n

## What the phone counts for this game, the graphics driver's share included (0: this system doesn't say).
static func process_mb() -> int:
	if OS.get_name() == "Android":  # the file below can't be opened there
		var debug: Object = JavaClassWrapper.wrap("android.os.Debug")
		return int(debug.call("getPss")) / 1024 if debug != null else 0
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	while f != null and not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("VmRSS:"):
			return line.trim_prefix("VmRSS:").strip_edges().to_int() / 1024
	return 0
