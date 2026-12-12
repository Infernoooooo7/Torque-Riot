extends TestCase
## M1-13: keyboard + gamepad actions exist and produce InputFrames; InputFrame serialization.

func after_each() -> void:
	for a in Controls.ACTIONS:
		Input.action_release(a)

func test_actions_have_key_and_joypad_events() -> void:
	for action in Controls.ACTIONS:
		assert_true(InputMap.has_action(action), action)
		var has_key := false
		var has_joy := false
		for ev in InputMap.action_get_events(action):
			has_key = has_key or ev is InputEventKey
			has_joy = has_joy or ev is InputEventJoypadButton or ev is InputEventJoypadMotion
		assert_true(has_key, action + " key")
		assert_true(has_joy, action + " joypad")

func test_throttle_action_sets_frame() -> void:
	var li := LocalInput.new()
	Input.action_press("throttle")
	var f := li.sample(5)
	assert_eq(f.throttle, 1.0)
	assert_eq(f.tick, 5)
	li.free()

func test_brake_gives_negative_throttle() -> void:
	var li := LocalInput.new()
	Input.action_press("brake")
	assert_eq(li.sample(1).throttle, -1.0)
	li.free()

func test_opposite_steer_cancels() -> void:
	var li := LocalInput.new()
	Input.action_press("steer_left")
	assert_eq(li.sample(1).steer, -1.0)
	Input.action_press("steer_right")
	assert_eq(li.sample(2).steer, 0.0)
	li.free()

func test_buttons_map_to_flags() -> void:
	var li := LocalInput.new()
	for a in ["drift", "fire", "rear", "look_back"]:
		Input.action_press(a)
	var f := li.sample(1)
	assert_true(f.drift and f.fire and f.rear_modifier and f.look_back)
	li.free()

func test_seq_increments() -> void:
	var li := LocalInput.new()
	var a := li.sample(1).seq
	var b := li.sample(2).seq
	assert_eq(b, a + 1)
	li.free()

func test_frame_round_trip_and_clamp() -> void:
	var f := InputFrame.make(0.5, -0.25, true, false, true, false)
	f.seq = 7
	f.tick = 99
	var g := InputFrame.from_array(f.to_array())
	assert_eq(g.to_array(), f.to_array())
	var wild := InputFrame.make(5.0, NAN)
	var c := wild.clamped()
	assert_eq(c.throttle, 1.0)
	assert_eq(c.steer, 0.0)
	assert_eq(InputFrame.from_array([1, 2]).to_array(), InputFrame.new().to_array(), "bad array -> neutral frame")
