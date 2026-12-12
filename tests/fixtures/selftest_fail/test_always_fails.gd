extends TestCase
## Fixture: must FAIL (assert).
func test_assert_fails() -> void:
	assert_eq(1 + 1, 3, "deliberate")
