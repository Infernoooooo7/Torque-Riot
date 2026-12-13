extends Node
## Autoload "Controls": creates the gameplay input actions at startup with keyboard and gamepad
## defaults (rebinding UI edits these later). Kept in code so tests can assert them.

const ACTIONS: PackedStringArray = ["throttle", "brake", "steer_left", "steer_right", "drift", "fire",
	"rear", "look_back", "pause", "fullscreen"]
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
	"fullscreen": [[KEY_F11], [JOY_BUTTON_BACK], []],
}
## PC mouse: left click fires, right click = Rear (Flip-Fire), middle button = drift.
const MOUSE := {"fire": [MOUSE_BUTTON_LEFT], "rear": [MOUSE_BUTTON_RIGHT], "drift": [MOUSE_BUTTON_MIDDLE]}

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
		for mb: int in MOUSE.get(action, []):
			var m := InputEventMouseButton.new()
			m.button_index = mb as MouseButton
			InputMap.action_add_event(action, m)
		for ax: Array in d[2]:
			var jm := InputEventJoypadMotion.new()
			jm.axis = int(ax[0]) as JoyAxis
			jm.axis_value = float(ax[1])
			InputMap.action_add_event(action, jm)

## F11 toggles fullscreen on PC.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen") and DisplayServer.get_name() != "headless":
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
