extends Control
## Main menu (placeholder until M6): Practice, Host or join a LAN game, Quit.

const PRACTICE := "res://src/main/drive_test.tscn"
const MULTIPLAYER := "res://src/ui/host_join.tscn"

func _ready() -> void:
	var v := UiKit.centered_root(self)
	var title := UiKit.label(v, "TORQUE RIOT")
	title.add_theme_font_size_override("font_size", 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not Net.last_message.is_empty():
		UiKit.label(v, Net.last_message, "Message")
		Net.last_message = ""
	var b1 := UiKit.button(v, "Practice (with bots)", func() -> void: get_tree().change_scene_to_file(PRACTICE), "Practice")
	var b2 := UiKit.button(v, "Multiplayer (LAN)", func() -> void: get_tree().change_scene_to_file(MULTIPLAYER), "Multiplayer")
	var b3 := UiKit.button(v, "Quit", func() -> void: get_tree().quit(), "Quit")
	UiKit.chain_focus([b1, b2, b3])
	b1.grab_focus.call_deferred()
