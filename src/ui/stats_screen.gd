extends Screen
## Stats & achievements (0.13.2): this device's counters and every achievement with its progress.

func _init() -> void:
	title_text = "Statistics"
	back_target = PROFILE

const PROFILE := "res://src/ui/profile.tscn"

const NUMBERS_W := 0.62  ## share of the numbers card against the achievements card
const COUNT_W := 90.0

func build() -> void:
	var cols := UiKit.columns(body)
	var numbers := UiKit.group(cols, "Your numbers", "NumbersCard")
	(numbers.get_parent() as Control).size_flags_stretch_ratio = NUMBERS_W
	for id: String in PlayerStats.STATS:
		var line := UiKit.columns(numbers, "Stat_" + id)
		UiKit.note(line, PlayerStats.LABELS[id])
		_right(UiKit.label(line, str(PlayerStats.get_stat(id)), "Count", "MenuValueLabel"))
	var all := PlayerStats.achievements()
	var goals := UiKit.group(cols, "Achievements: %d of %d" % [PlayerStats.unlocked_ids().size(), all.size()], "GoalsCard")
	for a: Dictionary in all:
		var goal := int(a["goal"])
		var have := mini(PlayerStats.get_stat(a["stat"]), goal)
		var box := VBoxContainer.new()
		box.name = "Ach_" + str(a["id"])
		box.modulate.a = 1.0 if have >= goal else LOCKED_ALPHA
		goals.add_child(box)
		var line := UiKit.columns(box, "Line")
		var title := UiKit.label(line, str(a["name"]), "", "MenuValueLabel")
		title.custom_minimum_size.x = 0
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_right(UiKit.label(line, "Done" if have >= goal else "%d / %d" % [have, goal], "Count", "MenuKickerLabel"))
		UiKit.note(box, str(a["desc"]))
		var bar := ProgressBar.new()
		bar.max_value = goal
		bar.value = have
		bar.show_percentage = false
		bar.theme_type_variation = "MenuProgress"
		bar.custom_minimum_size.y = BAR_H
		box.add_child(bar)

const LOCKED_ALPHA := 0.75
const BAR_H := 8.0

static func _right(l: Label) -> void:
	l.custom_minimum_size.x = COUNT_W
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
