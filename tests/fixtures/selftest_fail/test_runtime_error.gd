extends TestCase
## Fixture: must FAIL (script error, no assert).
func test_null_access() -> void:
	var n: Node = null
	n.get_name()
