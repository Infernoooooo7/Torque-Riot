extends Screen
## Credits: every asset from CREDITS.md (generated from assets/licenses.json) plus the project.

const CREDITS_FILE := "res://CREDITS.md"

var lines: PackedStringArray = []

func _init() -> void:
	title_text = "Credits"
	back_target = MENU

func build() -> void:
	UiKit.label(body, "Torque Riot — an original game. Built with Godot Engine (MIT, godotengine.org).", "About")
	UiKit.label(body, "Assets", "", "SectionLabel")
	lines = entries()
	if lines.is_empty():
		UiKit.label(body, "CREDITS.md is missing from this build.", "Missing", "DimLabel")
	for l in lines:
		var e := UiKit.label(body, l, "", "")
		e.custom_minimum_size.x = 0
	var done := UiKit.button(body, "Done", go_back, "Done")
	done.custom_minimum_size.x = 240

## Asset lines from CREDITS.md with the markdown markers removed.
static func entries() -> PackedStringArray:
	var out: PackedStringArray = []
	var text := FileAccess.get_file_as_string(CREDITS_FILE)
	for raw in text.split("\n"):
		var l := raw.strip_edges()
		if l.begins_with("- "):
			out.append(l.substr(2).replace("**", ""))
	return out
