extends Screen
## Touch layout editor (Settings > Controls): drag any button to move it, pick one and set its
## size; Save writes the layout to Prefs ("touch"/"buttons"). Opacity and left-handed mirror come
## from Settings and show here live.

const SETTINGS := "res://src/ui/settings.tscn"

var touch: TouchControls
var size_slider: HSlider
var selected_label: Label

func _init() -> void:
	title_text = "Touch layout"
	back_target = SETTINGS

func build() -> void:
	touch = TouchControls.new()
	touch.name = "Preview"
	touch.use_prefs = false
	touch.edit_mode = true
	touch.custom = {"left_handed": bool(Prefs.get_value("touch", "left_handed")),
		"opacity": maxf(0.6, float(Prefs.get_value("touch", "opacity"))),
		"buttons": (Prefs.get_value("touch", "buttons") as Dictionary).duplicate(true)}
	add_child(touch)
	move_child(touch, 1)  # above the backdrop, below the panel
	touch.button_selected.connect(_on_selected)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "CardPanel"
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	UiKit.label(v, "Drag a button to move it. Tap one, then set its size.", "Help", "DimLabel")
	selected_label = UiKit.label(v, "Selected: none", "Selected")
	size_slider = UiKit.slider(TouchControls.MIN_BUTTON_SCALE, TouchControls.MAX_BUTTON_SCALE, 0.05, 1.0,
		func(k: float) -> void:
			if not touch.selected.is_empty():
				touch.set_button_scale(touch.selected, k))
	size_slider.name = "Size"
	size_slider.editable = false
	UiKit.row(v, "Size", size_slider)
	var row := UiKit.hbox(v)
	var save := UiKit.button(row, "Save", save_layout, "Save", "PrimaryButton")
	save.custom_minimum_size.x = 200
	var reset := UiKit.button(row, "Reset", reset_layout, "Reset")
	reset.custom_minimum_size.x = 200

func _on_selected(b: String) -> void:
	selected_label.text = "Selected: %s" % TouchControls.LABELS[b]
	size_slider.editable = true
	size_slider.set_value_no_signal(touch.button_scale(b))

func save_layout() -> void:
	Prefs.set_value("touch", "buttons", (touch.custom.get("buttons", {}) as Dictionary).duplicate(true))
	go_back()

func reset_layout() -> void:
	touch.custom["buttons"] = {}
	touch.selected = ""
	touch.relayout()
	size_slider.editable = false
	selected_label.text = "Selected: none"
