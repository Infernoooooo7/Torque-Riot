extends Screen
## Pause (in a match): Resume, Photo (offline only), Settings, Leave. Practice really pauses; a LAN
## match keeps running.

signal leave_requested
signal photo_requested  ## Photo mode takes over the pause (offline only)

const SETTINGS := "res://src/ui/settings.tscn"

var lan: bool = false
var how_tips: PackedStringArray = []  ## the mode's own How to play lines (REDLINE); empty = kart battle's
var _handed_off: bool = false  ## photo mode holds the pause now: leaving doesn't resume

func _init() -> void:
	title_text = "Paused"
	overlay = true
	process_mode = Node.PROCESS_MODE_ALWAYS

func build() -> void:
	if lan:
		UiKit.label(body, "LAN match — the race keeps going while this menu is open.", "LanNote", "DimLabel")
	UiKit.button(body, "Resume", go_back, "Resume", "PrimaryButton")
	if not lan:  # never in a LAN match: the host simulation can't wait for one player
		UiKit.button(body, "Photo", open_photo, "Photo")
	UiKit.button(body, "Settings", open_settings, "Settings")
	UiKit.button(body, "How to play", func() -> void:
		var h: Screen = load("res://src/ui/how_to_play.tscn").instantiate()
		h.set("pauses", false)  # this menu already holds the pause
		if not how_tips.is_empty():
			h.set("tips", how_tips)
		get_parent().add_child.call_deferred(h), "HowTo")
	UiKit.button(body, "Leave match", func() -> void:
		_unpause()
		leave_requested.emit(), "Leave")
	if not lan:
		get_tree().paused = true

func open_photo() -> void:
	_handed_off = true
	photo_requested.emit()
	closed.emit()
	queue_free()

func open_settings() -> void:
	var s: Screen = load(SETTINGS).instantiate()
	s.overlay = true
	get_parent().add_child.call_deferred(s)
	s.closed.connect(func() -> void:
		if is_inside_tree():
			refocus())

func go_back() -> void:
	_unpause()
	super.go_back()

func _unpause() -> void:
	if not lan and not _handed_off and is_inside_tree():
		get_tree().paused = false

func _exit_tree() -> void:
	super._exit_tree()
	_unpause()
