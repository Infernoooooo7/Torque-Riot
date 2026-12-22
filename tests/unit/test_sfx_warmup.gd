extends TestCase
## Soak test (0.9.3): sounds were synthesised on first use, mid-match: the first smash built the
## horn + explosion (+ 38 ms for "Let's go!"), a visible hitch on a phone. Audio now builds every
## clip ahead of time, one per frame, while the player is still in the menus.

func test_every_sound_is_warmed_up_ahead_of_use() -> void:
	SfxSynth._cache.clear()
	Audio.warm_sfx()
	var t0 := Time.get_ticks_msec()
	while not Audio.sfx_warm and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	assert_true(Audio.sfx_warm, "warm-up finished")
	assert_true(Audio.warm_thread != OS.get_main_thread_id(), "built in the background: the menu never waits")
	for n in SfxSynth.NAMES:
		assert_true(SfxSynth._cache.has(n), n + " built ahead of use")
	assert_true(SfxSynth._cache.has("lets_go"), "Let's go! built ahead of use")
