extends TestCase
## M5-07: buses, positional SFX with pitch variation, engine pitch follows RPM, music intensity.

func test_buses_exist() -> void:
	for b in ["Master", "Music", "SFX", "UI", "Announcer", "Ambience"]:
		assert_ne(AudioServer.get_bus_index(b), -1, b)

func test_engine_pitch_rises_with_speed() -> void:
	var idle := EngineSound.pitch_hz(0.0, 22.0)
	var mid := EngineSound.pitch_hz(11.0, 22.0)
	var top := EngineSound.pitch_hz(22.0, 22.0)
	assert_true(idle < mid and mid < top, "%f < %f < %f" % [idle, mid, top])

func test_positional_sfx_with_pitch_jitter() -> void:
	var pitches := {}
	for i in 8:
		var p := Audio.play_at("hit", Vector3(i, 0, 0))
		assert_eq(str(p.bus), "SFX")
		assert_true(p.global_position.is_equal_approx(Vector3(i, 0, 0)), "positional")
		pitches[snappedf(p.pitch_scale, 0.0001)] = true
	assert_gt(float(pitches.size()), 1.0, "random pitch variation")

func test_synth_clips_are_generated() -> void:
	for n in ["explosion", "hit", "fire", "boost", "count", "horn", "ui_click", "ui_confirm"]:
		var s := SfxSynth.get_stream(n)
		assert_gt(float(s.data.size()), 100.0, n)

func test_music_intensifies_in_last_30s() -> void:
	Audio.set_round_time_left(120.0)
	assert_eq(Audio.music_intensity, 0.0)
	Audio.set_round_time_left(15.0)
	assert_near(Audio.music_intensity, 0.5, 0.01)
	Audio.set_round_time_left(0.0)
	assert_eq(Audio.music_intensity, 1.0)

func test_smash_ducks_music() -> void:
	Audio.duck(-6.0, 500.0)
	var user: float = Audio.user_db.get("Music", 0.0)
	assert_near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), user - 6.0, 0.1,
		"duck lowers the player's Music volume by 6 dB")

# ------------------------------------------------------------------ 2.2.1: buttons hum softly, they don't knock
const MENU := ["ui_tick", "ui_click", "ui_confirm", "ui_back", "ui_error"]
const LOUDEST := 0.25
const LONGEST := 0.35  ## s
const FADE_IN := 0.003  ## s before it may be near its loudest: a knock starts at once

func _samples(clip: String) -> PackedFloat32Array:
	var data := SfxSynth.get_stream(clip).data
	var out := PackedFloat32Array()
	for i in data.size() / 2:
		out.append(data.decode_s16(i * 2) / 32768.0)
	return out

func test_menu_sounds_are_soft_notes() -> void:
	for clip: String in MENU:
		var x := _samples(clip)
		var peak := 0.0
		var rough := 0.0
		var power := 0.0
		for i in x.size():
			peak = maxf(peak, absf(x[i]))
			power += x[i] * x[i]
			if i > 0:
				rough += (x[i] - x[i - 1]) * (x[i] - x[i - 1])
		assert_lt(x.size() / float(SfxSynth.RATE), LONGEST, clip + " is short")
		assert_gt(peak, 0.03, clip + " is heard")
		assert_lt(peak, LOUDEST, clip + " is quiet")
		for i in int(FADE_IN * SfxSynth.RATE):
			assert_lt(absf(x[i]), peak * 0.75, clip + " fades in")
		assert_lt(absf(x[-1]), 0.004, clip + " ends in silence")
		var hz := sqrt(rough / power) * SfxSynth.RATE / TAU  # the middle of what is heard
		assert_gt(hz, 250.0, clip + " is a note, not a thud (%.0f Hz)" % hz)
		assert_lt(hz, 1400.0, clip + " is never shrill (%.0f Hz)" % hz)
