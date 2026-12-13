extends Screen
## Pause (in a match): Resume, Settings, Leave. Practice really pauses; a LAN match keeps running.

signal leave_requested

const SETTINGS := "res://src/ui/settings.tscn"

var lan: bool = false

func _init() -> void:
	title_text = "Paused"
	overlay = true
	process_mode = Node.PROCESS_MODE_ALWAYS

func build() -> void:
	if lan:
		UiKit.label(body, "LAN match — the race keeps going while this menu is open.", "LanNote", "DimLabel")
	UiKit.button(body, "Resume", go_back, "Resume", "PrimaryButton")
	UiKit.button(body, "Settings", open_settings, "Settings")
	UiKit.button(body, "How to play", func() -> void:
		var h: Screen = load("res://src/ui/how_to_play.tscn").instantiate()
		h.set("pauses", false)  # this menu already holds the pause
		get_parent().add_child.call_deferred(h), "HowTo")
	UiKit.button(body, "Leave match", func() -> void:
		_unpause()
		leave_requested.emit(), "Leave")
	if not lan:
		get_tree().paused = true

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
	if not lan and is_inside_tree():
		get_tree().paused = false

func _exit_tree() -> void:
	super._exit_tree()
	_unpause()
