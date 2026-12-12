extends TestCase
## Fixture: must FAIL (error in _ready and deferred).
func _ready() -> void:
	push_error("deliberate _ready error")

func test_passes_otherwise() -> void:
	assert_true(true)
