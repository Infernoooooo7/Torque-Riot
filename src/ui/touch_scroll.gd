class_name TouchScroll
## Lists scroll under a thumb wherever it lands (2.0.2). Buttons and panels stop touches by default, so
## a drag that began on a card never reached its ScrollContainer. Everything inside a ScrollContainer
## passes them on instead; a drag past the deadzone cancels the press, a tap still presses.

const DEADZONE := 14  ## UI units a thumb may wander and still tap

## Called for every node that enters the tree (Transition).
static func adopt(n: Node) -> void:
	var c := n as Control
	if c == null:
		return
	if c is ScrollContainer:
		var s := c as ScrollContainer
		if s.scroll_deadzone < DEADZONE:
			s.scroll_deadzone = DEADZONE
	elif c.mouse_filter == Control.MOUSE_FILTER_STOP and not _drags_itself(c) and _in_scroll(c):
		c.mouse_filter = Control.MOUSE_FILTER_PASS

## Sliders, scroll bars and text boxes use the drag themselves.
static func _drags_itself(c: Control) -> bool:
	return c is Range or c is LineEdit or c is TextEdit or c.get_parent() is Range

static func _in_scroll(c: Control) -> bool:
	var p := c.get_parent()
	while p is Control:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false
