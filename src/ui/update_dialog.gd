extends Screen
## Update available (0.12.3): the new version, what's new, the download size, then Update now ->
## progress -> Android's install prompt. Later closes it. Opened by the main menu's launch check and
## by Settings > Updates. Android always asks the player to confirm the install (no silent updates
## for a sideloaded app); the first time it also asks to allow installs from Torque Riot.

const MB := 1024.0 * 1024.0

var info: Dictionary = {}  ## Updater.parse_release result
var updater: Updater
var _status: Label
var _bar: ProgressBar
var _go: Button
var _path: String = ""

func _init() -> void:
	title_text = "Update available"
	overlay = true

func build() -> void:
	UiKit.label(body, "Torque Riot %s is out (you have %s) · %.0f MB download" % [str(info.get("version", "?")),
		Updater.local_version(), float(info.get("size", 0)) / MB], "Versions")
	UiKit.label(body, "What's new", "", "SectionLabel")
	var notes := UiKit.label(body, Updater.plain_notes(str(info.get("notes", ""))), "Notes")
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.custom_minimum_size.x = NOTES_WIDTH
	_bar = ProgressBar.new()
	_bar.name = "Progress"
	_bar.custom_minimum_size = Vector2(NOTES_WIDTH, BAR_HEIGHT)
	_bar.visible = false
	body.add_child(_bar)
	_status = UiKit.label(body, "Android will ask you to confirm the install.", "Status", "DimLabel")
	var row := UiKit.hbox(body)
	_go = UiKit.button(row, "Update now", _on_go, "UpdateNow", "PrimaryButton")
	UiKit.button(row, "Later", go_back, "Later")

const NOTES_WIDTH := 760.0
const BAR_HEIGHT := 28.0

func _on_go() -> void:
	if not _path.is_empty():  # already downloaded: open the installer again (if the prompt was dismissed)
		_install()
		return
	if updater == null:
		updater = Updater.new()
		add_child(updater)
		updater.progress.connect(_on_progress)
		updater.failed.connect(_on_failed)
		updater.downloaded.connect(_on_downloaded)
	_go.disabled = true
	_bar.visible = true
	_on_progress(0.0, 0, 0)
	updater.download(info)

## Until the first byte arrives there is nothing to count: the bar just moves.
func _on_progress(fraction: float, got: int, total: int) -> void:
	_bar.indeterminate = got <= 0
	_bar.value = fraction * 100.0
	_status.text = "Connecting… this can take a few seconds" if got <= 0 else \
		"Downloading… %.1f / %.0f MB" % [got / MB, total / MB]

func _on_failed(reason: String) -> void:
	_status.text = reason + ". Try again."
	_go.disabled = false
	_bar.visible = false

func _on_downloaded(path: String) -> void:
	_path = path
	_go.disabled = false
	_go.text = "Install"
	_install()

func _install() -> void:
	var err := Updater.install(_path)
	_status.text = "Opening Android's installer… tap Install. First time: allow installs from Torque Riot, then come back." \
		if err == OK else "Couldn't open the installer (%s)" % error_string(err)
