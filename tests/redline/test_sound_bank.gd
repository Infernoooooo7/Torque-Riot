extends TestCase
## 2.9: REDLINE's sound jobs were still in the engine's queue when the game closed, and nobody collected them.

const JOBS := 24
const JOB_MS := 60

var _made: Array[int] = []

func _slow(i: int) -> AudioStreamWAV:
	OS.delay_msec(JOB_MS)
	_made.append(i)
	return AudioStreamWAV.new()

func test_closing_collects_every_job_without_making_the_rest() -> void:
	RedlineSoundBank.finish_all()
	for i in JOBS:
		RedlineSoundBank.ask("close_test_%d" % i, _slow.bind(i))
	RedlineSoundBank.close()
	assert_eq(RedlineSoundBank.pending(), 0, "nothing is left in the engine's queue")
	assert_true(_made.size() < JOBS, "the ones not begun are skipped, not made (%d of %d made)" % [_made.size(), JOBS])
	assert_true(RedlineSoundBank.clip("close_test_%d" % (JOBS - 1)) == null, "a skipped one is not kept as a clip")

func test_it_still_makes_sounds_afterwards() -> void:
	RedlineSoundBank.close()
	RedlineSoundBank.ask("after_close", _slow.bind(0))
	RedlineSoundBank.finish_all()
	assert_true(RedlineSoundBank.clip("after_close") != null, "a sound asked for later is made")
