extends Screen
## Title screen: logo, tagline, build info, "Tap to start" (any key / button too).

const NEXT := "res://src/ui/main_menu.tscn"

func build() -> void:
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 80)
	body.add_child(spacer)
	var logo := UiKit.label(body, "TORQUE RIOT", "Logo", "TitleLabel")
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var tag := UiKit.label(body, "Scrap-kart brawls in a rain-soaked harbor. LAN only.", "Tagline", "DimLabel")
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := CenterContainer.new()
	body.add_child(row)
	UiKit.button(row, "Tap to start", start, "Start", "PrimaryButton")
	var info := UiKit.label(body, "build %s · %s" % [ProjectSettings.get_setting("application/config/version"),
		OS.get_model_name()], "Build", "DimLabel")
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func start() -> void:
	UiKit.go(self, NEXT)

func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed() \
			and not event.is_action("ui_accept"):
		get_viewport().set_input_as_handled()
		start()
