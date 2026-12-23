class_name RedlineFinishCard
extends Control
## The finish card: your place in huge type, then time, best lap, top speed and drift metres. Slides in
## (fades with reduced motion); CONTINUE, or any confirm press, closes it.

signal closed

const SIZE := Vector2(760, 470)
const EDGE := 12.0  ## least room above and below the card
const SLIDE := 16.0
const ENTER_S := 0.24

var result: Dictionary = {}
var total: int = 0
var finished: bool = true
var continue_button: Button
var values: Dictionary = {}  ## row name -> Label (tests read them)

func _ready() -> void:
	name = "FinishCard"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # already in the tree
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	var room := get_viewport_rect().size.y - EDGE * 2.0
	panel.custom_minimum_size = Vector2(SIZE.x, minf(SIZE.y, room))
	panel.theme_type_variation = "RlGlassPanel"
	center.add_child(panel)
	var col := UiKit.vbox(panel)
	var top := UiKit.hbox(col)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	_label(top, str(result.get("place_label", RacePanel.ordinal(int(result.get("place", 0))))).to_upper() if finished else "DNF", "RacePlaceLabel", "place")
	if finished and total > 1:
		_label(top, "of %d" % total, "RaceTotalLabel", "of").size_flags_vertical = Control.SIZE_SHRINK_END
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	var page := ScrollContainer.new()  # 2.1.1: the numbers scroll on a low screen; Continue stays on it
	page.name = "Page"
	page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(page)
	page.add_child(grid)
	var arcade := RedlineArcade.by_id(str(result.get("arcade", "")))
	if arcade != null:
		_row(grid, arcade.title, arcade.points_text(float(result.get("points", 0.0))), "points")
	_row(grid, "Time", RedlineHudModel.clock(float(result.get("time", 0.0))) if finished else "—", "time")
	var best := float(result.get("best_lap", 0.0))
	_row(grid, "Best lap", RedlineHudModel.clock(best) if best > 0.0 else "—", "best_lap")
	_row(grid, "Top speed", "%d km/h" % roundi(float(result.get("top_speed", 0.0))), "top_speed")
	_row(grid, "Drifted", "%d m" % roundi(float(result.get("drift_m", 0.0))), "drift_m")
	continue_button = UiKit.button(col, "Continue", close, "Continue", "RlPrimaryButton")
	continue_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.custom_minimum_size.y = grid.get_combined_minimum_size().y  # every number, where the screen has room
	page.custom_minimum_size.y -= maxf(0.0, panel.get_combined_minimum_size().y - room)
	_focus.call_deferred()
	modulate.a = 0.0
	var tw := create_tween().set_ignore_time_scale(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).set_parallel()
	tw.tween_property(self, "modulate:a", 1.0, ENTER_S)
	if not Prefs.reduced_motion():
		center.position.y = SLIDE
		tw.tween_property(center, "position:y", 0.0, ENTER_S)

func _focus() -> void:
	if is_inside_tree() and is_instance_valid(continue_button) and continue_button.is_inside_tree():
		continue_button.grab_focus()

func _row(grid: GridContainer, title: String, value: String, key: String) -> void:
	_label(grid, title, "RaceCardDimLabel", key + "_title").custom_minimum_size.x = 220.0
	_label(grid, value, "RaceCardLabel", key).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _label(parent: Control, text: String, variation: StringName, key: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	parent.add_child(l)
	values[key] = l
	return l

func close() -> void:
	closed.emit()
