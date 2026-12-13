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
	for n in ["explosion", "hit", "fire", "pickup", "boost", "beep", "horn", "ui_click", "ui_confirm"]:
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
