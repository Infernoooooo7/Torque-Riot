extends TestCase
## Fixture: must FAIL (never finishes).
signal never_emitted
func test_hangs() -> void:
	await never_emitted
