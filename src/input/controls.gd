extends Node
## Autoload "Controls": creates the gameplay input actions at startup with keyboard and gamepad
## defaults (rebinding UI edits these later). Kept in code so tests can assert them.

const ACTIONS: PackedStringArray = ["throttle", "brake", "steer_left", "steer_right", "drift", "fire",
	"rear", "look_back", "pause", "camera"]
const DEADZONE := 0.2

## action -> [keycodes], [joy buttons], [[axis, direction]]
const DEFAULTS := {
	"throttle": [[KEY_W, KEY_UP], [JOY_BUTTON_A], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]]],
	"brake": [[KEY_S, KEY_DOWN], [JOY_BUTTON_B], [[JOY_AXIS_TRIGGER_LEFT, 1.0]]],
	"steer_left": [[KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]]],
	"steer_right": [[KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]]],
	"drift": [[KEY_SHIFT, KEY_SPACE], [JOY_BUTTON_RIGHT_SHOULDER], []],
	"fire": [[KEY_J, KEY_CTRL], [JOY_BUTTON_X], []],
	"rear": [[KEY_K], [JOY_BUTTON_LEFT_SHOULDER], []],
	"look_back": [[KEY_L], [JOY_BUTTON_Y], []],
	"pause": [[KEY_ESCAPE, KEY_P], [JOY_BUTTON_START], []],
	"camera": [[KEY_C], [JOY_BUTTON_BACK], []],  ## 1.0.15: cycle the camera view (presentation only)
}

func _enter_tree() -> void:
	ensure_actions()

static func ensure_actions() -> void:
	for action: String in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, DEADZONE)
		var d: Array = DEFAULTS[action]
		for key: int in d[0]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key as Key
			InputMap.action_add_event(action, ev)
		for btn: int in d[1]:
			var jb := InputEventJoypadButton.new()
			jb.button_index = btn as JoyButton
			InputMap.action_add_event(action, jb)
		for ax: Array in d[2]:
			var jm := InputEventJoypadMotion.new()
			jm.axis = int(ax[0]) as JoyAxis
			jm.axis_value = float(ax[1])
			InputMap.action_add_event(action, jm)
