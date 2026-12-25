class_name CrashCard
extends Screen
## The start after the game closed by itself (2.17.1): where it was, what Android wrote down about it, and the
## whole report behind one button. The player had to find Settings before, and thought the report was gone.
## Nothing is sent anywhere.

const PLACE := "reading Android's record"  ## should that ever end the game, it isn't read again
const REPORT_H := 300.0

func _init() -> void:
	title_text = "The game closed by itself"
	overlay = true

## Once, on the first page after such a stop.
static func open_on(page: Screen) -> void:
	if not BlackBox.just_died or not OS.has_feature("android"):
		return
	BlackBox.just_died = false
	page.add_child((load("res://src/ui/crash_card.tscn") as PackedScene).instantiate())

## Android's words, kept in the game's own file from now on.
static func ask_android() -> void:
	if BlackBox.died_on(PLACE):
		return
	var was := BlackBox.place()
	BlackBox.at(PLACE)
	BlackBox.keep(ExitReason.read())
	BlackBox.at(was)

func build() -> void:
	ask_android()
	var text := PhoneReport.build(PhoneReport.collect(false))
	var card := UiKit.group(body, "What happened")
	UiKit.note(card, "It stopped at: %s" % BlackBox.last_stop, "Where")
	for d in BlackBox.deaths:
		UiKit.note(card, "Android says: %s" % d)
	var status := UiKit.note(card, "Copy the report and paste it to the developer. It has no name in it and stays in Settings too.", "Status")
	var row := UiKit.hbox(card)
	UiKit.button(row, "Copy report", func() -> void:
		PhoneReport.put_on_clipboard(text)
		status.text = PhoneReport.COPIED_TEXT, "CopyReport", "PrimaryButton")
	UiKit.button(row, "Close", go_back, "Close")
	var box := TextEdit.new()
	box.name = "ReportText"
	box.editable = false
	box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.custom_minimum_size.y = REPORT_H
	box.text = text
	card.add_child(box)

func first_focus() -> Control:
	return find_child("CopyReport", true, false) as Control
