extends Screen
## The first start after an update (2.14.0): a plain page with a bar while ShaderPrep works. Nothing 3D may be
## drawn before it is through; then the launch screen opens.

const BAR_H := 8.0
const STILL_S := 10.0  ## the page draws on but nothing moves: something went wrong in there
const FRAME_S := 0.1  ## the most one frame counts for that: a long one is work

var prep := ShaderPrep.new()
var _bar: ProgressBar
var _still: float = 0.0
var _through: bool = false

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
	prep.moved.connect(func(share: float) -> void:
		_bar.value = share
		_still = 0.0)
	prep.finished.connect(_leave)
	add_child(prep)
	move_child(prep, 0)  # what it draws stays under the page
	prep.run.call_deferred()

## An error ends the work without a word. The game must open all the same.
func _process(delta: float) -> void:
	_still += minf(delta, FRAME_S)
	if _still > STILL_S and not _through:
		prep.give_up()
		_leave()

func _leave() -> void:
	if not _through:
		_through = true
		_go_on()

func _go_on() -> void:
	get_tree().change_scene_to_file.call_deferred(LAUNCH)
