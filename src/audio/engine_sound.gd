class_name EngineSound
extends AudioStreamPlayer3D
## Layered engine for a kart (SPEC §9): a sawtooth + sub-sine + rumble noise synthesised in real
## time, pitch following RPM (from speed), louder under throttle. Positional, on the SFX bus.

const MIX_RATE := 22050.0
const IDLE_HZ := 38.0
const MAX_HZ := 150.0

var kart: Kart
var _gen: AudioStreamGeneratorPlayback
var _phase: float = 0.0
var _sub: float = 0.0
var _rng := RandomNumberGenerator.new()

func setup(p_kart: Kart) -> void:
	kart = p_kart
	var g := AudioStreamGenerator.new()
	g.mix_rate = MIX_RATE
	g.buffer_length = 0.1
	stream = g
	bus = "SFX"
	unit_size = 6.0
	max_distance = 60.0
	attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	play()
	_gen = get_stream_playback() as AudioStreamGeneratorPlayback

## Engine fundamental (Hz) for a forward speed: idle at standstill, rising with RPM.
static func pitch_hz(speed: float, max_speed: float) -> float:
	var rpm := clampf(absf(speed) / maxf(max_speed, 0.1), 0.0, 1.3)
	return IDLE_HZ + (MAX_HZ - IDLE_HZ) * rpm

func _process(_delta: float) -> void:
	if _gen == null or kart == null:
		return
	var hz := pitch_hz(kart.get_speed(), kart.tuning.max_speed)
	var load := 0.55 + 0.45 * maxf(0.0, kart.get_input().throttle)
	if kart.ghost or kart.disabled:
		load = 0.0
	var frames := _gen.get_frames_available()
	for i in frames:
		_phase = fmod(_phase + hz / MIX_RATE, 1.0)
		_sub = fmod(_sub + hz * 0.5 / MIX_RATE, 1.0)
		var saw := _phase * 2.0 - 1.0
		var v := (saw * 0.35 + sin(TAU * _sub) * 0.45 + _rng.randf_range(-1, 1) * 0.08) * load * 0.5
		_gen.push_frame(Vector2(v, v))
