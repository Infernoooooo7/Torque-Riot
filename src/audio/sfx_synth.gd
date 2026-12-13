class_name SfxSynth
extends RefCounted
## Procedurally generated sound effects (original, no asset licence needed): short PCM clips built
## from noise, sines and envelopes. Cached per name.

const RATE := 22050

static var _cache: Dictionary = {}

static func get_stream(sfx_name: String) -> AudioStreamWAV:
	if not _cache.has(sfx_name):
		_cache[sfx_name] = _make(sfx_name)
	return _cache[sfx_name]

static func _make(sfx_name: String) -> AudioStreamWAV:
	match sfx_name:
		"explosion":
			return _render(0.9, func(t: float, rng: RandomNumberGenerator) -> float:
				var env := exp(-t * 5.0)
				return (rng.randf_range(-1, 1) * 0.8 + sin(TAU * 48.0 * t) * 0.6) * env)
		"hit":
			return _render(0.35, func(t: float, rng: RandomNumberGenerator) -> float:
				var env := exp(-t * 14.0)
				return (sin(TAU * 620.0 * t) * 0.5 + sin(TAU * 1310.0 * t) * 0.3 + rng.randf_range(-1, 1) * 0.4) * env)
		"fire":
			return _render(0.18, func(t: float, rng: RandomNumberGenerator) -> float:
				return rng.randf_range(-1, 1) * exp(-t * 30.0) + sin(TAU * 180.0 * t) * exp(-t * 20.0) * 0.5)
		"pickup":
			return _render(0.25, func(t: float, _rng: RandomNumberGenerator) -> float:
				return sin(TAU * (500.0 + 1400.0 * t) * t) * 0.5 * (1.0 - t / 0.25))
		"boost":
			return _render(0.6, func(t: float, rng: RandomNumberGenerator) -> float:
				return rng.randf_range(-1, 1) * sin(PI * t / 0.6) * 0.5)
		"beep":
			return _render(0.12, func(t: float, _rng: RandomNumberGenerator) -> float:
				return sin(TAU * 1250.0 * t) * 0.45)
		"horn":
			return _render(1.2, func(t: float, _rng: RandomNumberGenerator) -> float:
				var f := 220.0 if fmod(t, 0.6) < 0.3 else 165.0
				return (sin(TAU * f * t) + 0.4 * sin(TAU * f * 2.0 * t)) * 0.35 * minf(1.0, (1.2 - t) * 4.0))
		"ui_click":
			return _render(0.05, func(t: float, _rng: RandomNumberGenerator) -> float:
				return sin(TAU * 2200.0 * t) * exp(-t * 80.0) * 0.4)
		"ui_confirm":
			return _render(0.16, func(t: float, _rng: RandomNumberGenerator) -> float:
				var f := 660.0 if t < 0.07 else 990.0
				return sin(TAU * f * t) * exp(-t * 12.0) * 0.4)
	return _render(0.05, func(_t: float, _rng: RandomNumberGenerator) -> float: return 0.0)

static func _render(seconds: float, fn: Callable) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in n:
		var v: float = clampf(fn.call(float(i) / RATE, rng), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s
