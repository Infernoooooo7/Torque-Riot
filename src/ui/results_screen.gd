extends Screen
## Round results (SPEC §9): podium for the top three, awards, Rematch (host) and Menu.

signal rematch_requested
signal menu_requested
signal lobby_requested

const PODIUM_H: Array[float] = [120.0, 170.0, 90.0]  ## 2nd, 1st, 3rd block heights
const CELL_W := 104.0
const AWARD_W := 220.0
const CUP_ROWS_SHOWN := 8
const RACE_ROWS_SHOWN := 8
const RACE_COLUMNS: Array[String] = ["Pos", "Driver", "Time", "Best lap", "Pts"]
const PODIUM_COLORS: Array[Color] = [Color(0.6, 0.62, 0.66), Color(1.0, 0.54, 0.12), Color(0.55, 0.35, 0.2)]

var standings: Array = []  ## [[kart_id, name, score], ...] best first
var awards: Dictionary = {}
var can_rematch: bool = false
var lan: bool = false  ## LAN match: the host can take everyone back to the lobby
var cup_title: String = ""  ## Cup race: "Riot Cup — race 2 of 4"
var cup_rows: Array = []  ## Cup totals after this race: [[name, points], ...]
var cup_final: bool = false  ## the last race of the Cup
var daily_lines: PackedStringArray = []  ## Daily Challenge: ["Daily best: …", gold verdict]
var race_rows: Array = []  ## Race: [[place, name, time/gap/DNF, best lap, points], ...] (RaceMode.race_rows)

func _init() -> void:
	title_text = "Round over"
	overlay = true

func build() -> void:
	if back_button != null:
		back_button.visible = false  # pick Rematch or Menu
	var cols := UiKit.columns(body)
	var stand := UiKit.group(cols, "Podium", "PodiumCard")
	var podium := HBoxContainer.new()
	podium.name = "Podium"
	podium.alignment = BoxContainer.ALIGNMENT_CENTER
	stand.add_child(podium)
	var places := ["2nd", "1st", "3rd"]
	var order := [1, 0, 2]
	for i in 3:
		var idx: int = order[i]
		if idx >= standings.size():
			continue
		var r: Array = standings[idx]
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_END
		var name_l := Label.new()
		name_l.text = "%s\n%d" % [r[1], r[2]]
		name_l.theme_type_variation = "MenuValueLabel"
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(name_l)
		var block := ColorRect.new()
		block.custom_minimum_size = Vector2(150, PODIUM_H[i])
		block.color = PODIUM_COLORS[i]
		col.add_child(block)
		var place := Label.new()
		place.text = places[i]
		place.theme_type_variation = "SectionLabel"
		place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(place)
		podium.add_child(col)
	var tables := UiKit.vbox(cols)
	tables.name = "Tables"
	tables.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not race_rows.is_empty():
		var race := UiKit.group(tables, "Race result", "RaceCard")
		var grid := GridContainer.new()
		grid.name = "RaceTable"
		grid.columns = RACE_COLUMNS.size()
		for h: String in RACE_COLUMNS:
			UiKit.note(grid, h)
		for row: Array in race_rows.slice(0, RACE_ROWS_SHOWN):
			for v: Variant in row:
				UiKit.label(grid, str(v)).custom_minimum_size.x = CELL_W
		race.add_child(grid)
	if not daily_lines.is_empty():
		UiKit.label(UiKit.group(tables, "Daily Challenge", "DailyCard"), "\n".join(daily_lines), "DailyResult")
	if not cup_rows.is_empty():
		var cup := UiKit.group(tables, "")
		UiKit.label(cup, ("%s — FINAL" % cup_title.get_slice(" — ", 0)) if cup_final else cup_title, "CupTitle", "MenuGroupLabel")
		var lines: PackedStringArray = []
		for i in mini(cup_rows.size(), CUP_ROWS_SHOWN):
			lines.append("%d. %s  %d" % [i + 1, cup_rows[i][0], cup_rows[i][1]])
		if cup_final:
			lines.insert(0, "CUP WINNER: %s" % cup_rows[0][0])
		UiKit.label(cup, "\n".join(lines), "CupTable")
	if not awards.is_empty():
		var won := UiKit.group(tables, "Awards")
		for award: String in awards:
			var line := UiKit.columns(won, "Award")
			UiKit.note(line, award)
			UiKit.label(line, str(awards[award]), "", "MenuValueLabel").custom_minimum_size.x = AWARD_W
	tables.visible = tables.get_child_count() > 0
	var row := UiKit.footer(self)
	var rematch := UiKit.button(row, "Rematch", func() -> void: rematch_requested.emit(), "Rematch", "MenuPlayButton")
	rematch.visible = can_rematch
	if not cup_rows.is_empty():
		rematch.text = "New cup" if cup_final else "Next race"
	var lobby := UiKit.button(row, "Back to lobby", func() -> void: lobby_requested.emit(), "Lobby", "MenuButton2")
	lobby.visible = can_rematch and lan
	UiKit.button(row, "Menu", func() -> void: menu_requested.emit(), "Menu", "MenuButton2")
	if lan and not can_rematch:
		UiKit.label(body, "The host can start a rematch or take everyone back to the lobby.", "WaitHost", "DimLabel")

func _unhandled_input(_event: InputEvent) -> void:
	pass  # Esc is no Back here; the phone's Back gesture is (go_back)

## The phone's Back leads to the menu (2.1.1). In a LAN match it does nothing: Menu is a button there.
func can_go_back() -> bool:
	return not lan and is_visible_in_tree() and top() == self

func go_back() -> void:
	Audio.play_ui("ui_back")
	menu_requested.emit()
