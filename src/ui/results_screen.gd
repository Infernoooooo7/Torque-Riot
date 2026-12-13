extends Screen
## Round results (SPEC §9): podium for the top three, awards, Rematch (host) and Menu.

signal rematch_requested
signal menu_requested
signal lobby_requested

const PODIUM_H: Array[float] = [120.0, 170.0, 90.0]  ## 2nd, 1st, 3rd block heights
const PODIUM_COLORS: Array[Color] = [Color(0.6, 0.62, 0.66), Color(1.0, 0.54, 0.12), Color(0.55, 0.35, 0.2)]

var standings: Array = []  ## [[kart_id, name, score], ...] best first
var awards: Dictionary = {}
var can_rematch: bool = false
var lan: bool = false  ## LAN match: the host can take everyone back to the lobby

func _init() -> void:
	title_text = "Round over"
	overlay = true

func build() -> void:
	if back_button != null:
		back_button.visible = false  # pick Rematch or Menu
	var podium := HBoxContainer.new()
	podium.name = "Podium"
	podium.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(podium)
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
	if not awards.is_empty():
		UiKit.label(body, "Awards", "", "SectionLabel")
	for award: String in awards:
		UiKit.label(body, "%s — %s" % [award, awards[award]])
	var row := UiKit.hbox(body)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var rematch := UiKit.button(row, "Rematch", func() -> void: rematch_requested.emit(), "Rematch", "PrimaryButton")
	rematch.visible = can_rematch
	var lobby := UiKit.button(row, "Back to lobby", func() -> void: lobby_requested.emit(), "Lobby")
	lobby.visible = can_rematch and lan
	UiKit.button(row, "Menu", func() -> void: menu_requested.emit(), "Menu")
	if lan and not can_rematch:
		UiKit.label(body, "The host can start a rematch or take everyone back to the lobby.", "WaitHost", "DimLabel")

func _unhandled_input(_event: InputEvent) -> void:
	pass  # no Back here
