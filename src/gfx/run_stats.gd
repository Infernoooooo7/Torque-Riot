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
