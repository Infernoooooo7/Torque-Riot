extends Screen
## The first start after an update (2.14.0): a plain page with a bar while ShaderPrep works. Nothing 3D may be
## drawn before it is through; then the launch screen opens.

const BAR_H := 8.0

var prep := ShaderPrep.new()
var _bar: ProgressBar

func _init() -> void:
	is_home = true
	music = false  # the start-up show brings its own sound

func build() -> void:
	(body.get_parent() as Control).visible = false
	RedlineTab.text(header, "TORQUE RIOT", "LaunchBrandLabel", "Logo").vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var col := RedlineTab.column(frame, true)
	col.name = "Words"
	col.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	RedlineTab.text(col, "Preparing graphics", "MenuTitleLabel", "What")
	RedlineTab.text(col, "This happens once after each update.", "MenuTextLabel", "Why")
	_bar = ProgressBar.new()
	_bar.name = "Progress"
	_bar.theme_type_variation = "MenuProgress"
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.custom_minimum_size.y = BAR_H
	col.add_child(_bar)
	prep.moved.connect(func(share: float) -> void: _bar.value = share)
	prep.finished.connect(func() -> void: get_tree().change_scene_to_file.call_deferred(LAUNCH))
	add_child(prep)
	move_child(prep, 0)  # what it draws stays under the page
	prep.run.call_deferred()
