class_name Updater
extends Node
## In-app updater (0.12.3). check(): ask GitHub Releases for the latest build; `checked` gives
## {version, notes, url, size, page} when it is newer than this one, {} when up to date, or {error}.
## download(): fetch the APK into user://updates (the app's own files, which Godot's FileProvider
## shares with the installer), reporting `progress`; a broken download goes on where it stopped (2.17). install(): hand the APK to Android's package
## installer (OS.shell_open on a local file -> content URI -> install prompt). Android never lets a
## sideloaded app update itself silently: the player confirms the install, and the very first time
## also allows "Install unknown apps" for Torque Riot.

signal checked(info: Dictionary)
signal progress(fraction: float, bytes: int, total: int)
signal downloaded(path: String)
signal failed(reason: String)

const CONFIG: UpdateConfig = preload("res://data/updates.tres")
const DOWNLOAD_DIR := "user://updates"

static var launch_checked: bool = false  ## one launch check per app run

var api_url: String = CONFIG.releases_api  ## tests point this at a local server
var _check_http: HTTPRequest
var _dl_http: HTTPRequest
var stall_s: float = CONFIG.stall_s
var _total: int = 0
var _url: String = ""
var _path: String = ""  ## the finished APK
var _have: int = 0  ## bytes earlier tries brought
var _body: int = 0  ## bytes this answer promises
var _tries: int = 0
var _got: int = 0
var _still: float = 0.0  ## s since the last new byte

const HTTP_NOT_FOUND := 404
const HTTP_OK := 200
const HTTP_PARTIAL := 206  ## the rest of a file
const PART := ".part"
const IN := ".in"  ## what HTTPRequest writes to, and deletes when the line breaks
const MORE := ".more"  ## so it gets another name at once: a file can be renamed while it is written
const JOIN_CHUNK := 8 << 20  ## bytes copied a frame
const DOWNLOAD_CHUNK := 1 << 20  ## bytes read a frame at most: 60 MB/s at 60 FPS

## What Settings shows for a check result.
static func status_text(info: Dictionary) -> String:
	if info.has("error"):
		return str(info["error"])
	if bool(info.get("none_published", false)):
		return "No update has been published yet. You have build %s." % local_version()
	if info.has("version"):
		return "Torque Riot %s is available." % str(info["version"])
	return "You're up to date."

static func local_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))

static func version_parts(v: String) -> Array[int]:
	var out: Array[int] = []
	for p in v.strip_edges().trim_prefix("v").split("."):
		out.append(p.to_int())
	return out

static func is_newer(remote: String, local: String) -> bool:
	var a := version_parts(remote)
	var b := version_parts(local)
	for i in maxi(a.size(), b.size()):
		var x := a[i] if i < a.size() else 0
		var y := b[i] if i < b.size() else 0
		if x != y:
			return x > y
	return false

## The update on offer in a GitHub "latest release" reply, or {} (not newer, no APK, bad data).
static func parse_release(data: Variant, asset_name: String, local: String) -> Dictionary:
	if not data is Dictionary or not (data as Dictionary).has("tag_name"):
		return {}
	var tag := str(data["tag_name"])
	if not is_newer(tag, local):
		return {}
	for a: Variant in data.get("assets", []):
		if a is Dictionary and str(a.get("name", "")) == asset_name:
			return {"version": tag.trim_prefix("v"), "notes": str(data.get("body", "")),
				"url": str(a.get("browser_download_url", "")), "size": int(a.get("size", 0)),
				"page": str(data.get("html_url", ""))}
	return {}

## The quiet check when the game starts, once per run: only an available update shows anything.
static func check_on_launch(screen: Screen) -> void:
	if not should_check_on_launch(OS.has_feature("android"), bool(Prefs.get_value("profile", "update_check"))):
		return
	launch_checked = true
	clear_installed()
	var up := Updater.new()
	screen.add_child(up)
	up.checked.connect(func(info: Dictionary) -> void:
		up.queue_free()
		if info.has("version"):
			var d: Screen = load("res://src/ui/update_dialog.tscn").instantiate()
			d.set("info", info)
			screen.add_child(d))
	up.check()

## The build that was just installed, and older ones, needn't stay on the phone as files too.
static func clear_installed(local: String = local_version()) -> void:
	for f in DirAccess.get_files_at(DOWNLOAD_DIR):
		if not is_newer(f.trim_prefix("torque_riot-").get_slice(".apk", 0), local):
			DirAccess.remove_absolute(DOWNLOAD_DIR.path_join(f))

static func should_check_on_launch(is_android: bool, pref_on: bool) -> bool:
	return is_android and pref_on and not launch_checked and updates_allowed()

## The cinematic test build (0.14.4) is its own app: a downloaded update would install the normal one.
static func updates_allowed(cinematic: bool = OS.has_feature("cinematic")) -> bool:
	return not cinematic

func _ready() -> void:
	_check_http = HTTPRequest.new()
	_check_http.timeout = CONFIG.timeout_s
	add_child(_check_http)
	_check_http.request_completed.connect(_on_checked)
	_dl_http = HTTPRequest.new()
	# No thread: a threaded HTTPRequest reads with blocking calls, so stopping it (Later, a dead connection)
	# froze the game until the server answered. Read a frame at a time, a big download still flies.
	_dl_http.download_chunk_size = DOWNLOAD_CHUNK
	_dl_http.body_size_limit = -1
	add_child(_dl_http)
	_dl_http.request_completed.connect(_on_downloaded)
	set_process(false)

func check() -> void:
	if not updates_allowed():
		checked.emit({"error": "The Cinematic test build doesn't update itself: updates come with the normal app"})
		return
	if _check_http == null:
		await ready
	var err := _check_http.request(api_url, ["Accept: application/vnd.github+json", "User-Agent: " + CONFIG.user_agent])
	if err != OK:
		checked.emit({"error": "Couldn't start the check (%s)" % error_string(err)})

func _on_checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == HTTP_NOT_FOUND:
		checked.emit({"none_published": true})  # no release exists yet: nothing to update to (1.0.2)
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		checked.emit({"error": "Couldn't reach the update server (offline?)" if result != HTTPRequest.RESULT_SUCCESS
			else "Update server said %d" % code})
		return
	checked.emit(parse_release(JSON.parse_string(body.get_string_from_utf8()), CONFIG.asset_name, local_version()))

func download(info: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(DOWNLOAD_DIR)
	_path = DOWNLOAD_DIR.path_join("torque_riot-%s.apk" % str(info.get("version", "new")))
	clear_old(_path.get_file())
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	_total = int(info.get("size", 0))
	_url = str(info.get("url", ""))
	_tries = 0
	_ask()

## A build is up to a gigabyte (2.17): what an earlier try fetched stays in <file>.part, and only the rest is asked for.
func _ask() -> void:
	_have = _length(_path + PART)
	if _total > 0 and _have >= _total:  # only the last step was missing, or it is junk
		if _have == _total:
			_finish.call_deferred()
			return
		_have = 0
	if _have == 0 and FileAccess.file_exists(_path + PART):
		DirAccess.remove_absolute(_path + PART)
	var headers: PackedStringArray = ["User-Agent: " + CONFIG.user_agent]
	if _have > 0:
		headers.append("Range: bytes=%d-" % _have)
	_body = 0
	for f: String in [IN, MORE]:
		if FileAccess.file_exists(_path + f):
			DirAccess.remove_absolute(_path + f)
	_dl_http.download_file = _path + IN
	var err := _dl_http.request(_url, headers)
	if err != OK:
		failed.emit("Couldn't start the download (%s)" % error_string(err))
		return
	_got = 0
	_still = 0.0
	set_process(true)

func _catch() -> void:
	if FileAccess.file_exists(_path + IN):
		DirAccess.rename_absolute(_path + IN, _path + MORE)

static func _length(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_length() if f != null else 0

## Everything but this version's own files goes: old builds would fill the phone.
static func clear_old(keep: String) -> void:
	for f in DirAccess.get_files_at(DOWNLOAD_DIR):
		if keep.is_empty() or not f.begins_with(keep):
			DirAccess.remove_absolute(DOWNLOAD_DIR.path_join(f))

## Puts what just came behind what was there, a piece a frame. A server that ignored the wish sent it all: that replaces it.
func _join() -> void:
	var came := _length(_path + MORE)
	if came == 0:
		return
	if _have == 0 or (_body > 0 and _body != _total - _have):
		DirAccess.rename_absolute(_path + MORE, _path + PART)
		return
	var from := FileAccess.open(_path + MORE, FileAccess.READ)
	var to := FileAccess.open(_path + PART, FileAccess.READ_WRITE)
	to.seek_end()
	while from.get_position() < came:
		to.store_buffer(from.get_buffer(JOIN_CHUNK))
		await get_tree().process_frame
	from.close()
	to.close()
	DirAccess.remove_absolute(_path + MORE)

func _process(delta: float) -> void:
	_catch()
	_body = maxi(_body, _dl_http.get_body_size())
	var got := _dl_http.get_downloaded_bytes()
	_still = 0.0 if got != _got else _still + delta
	_got = got
	if _still > stall_s:
		_dl_http.cancel_request()
		_broke("The download stopped: no answer from the server")
		return
	var before := _have if _have > 0 and _body == _total - _have else 0
	var total := _total if _total > 0 else _body
	progress.emit(clampf(float(before + got) / float(maxi(1, total)), 0.0, 1.0), before + got if got > 0 else 0, total)

## The line went dead: go on from there by itself while that still brings something, then say so.
func _broke(reason: String) -> void:
	set_process(false)
	var came := _length(_path + MORE)  # the request has forgotten its own count by now
	await _join()
	if came > 0 and _tries < CONFIG.retries:
		_tries += 1
		_ask()
	else:
		failed.emit(reason)

func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _bytes: PackedByteArray) -> void:
	_catch()
	_body = maxi(_body, _dl_http.get_body_size())
	if result != HTTPRequest.RESULT_SUCCESS:
		_broke("Download failed (network)")
		return
	set_process(false)
	if code != HTTP_OK and code != HTTP_PARTIAL:
		DirAccess.remove_absolute(_path + MORE)  # a page of words, not the game
		failed.emit("Download failed (%d)" % code)
		return
	await _join()
	_finish()

func _finish() -> void:
	set_process(false)
	var size := _length(_path + PART)
	if not is_whole(size, _total):
		DirAccess.remove_absolute(_path + PART)
		failed.emit("The download was cut off")
		return
	DirAccess.rename_absolute(_path + PART, _path)
	progress.emit(1.0, size, size)
	downloaded.emit(_path)

## Every byte the release promised (0 = it didn't say).
static func is_whole(got: int, promised: int) -> bool:
	return promised <= 0 or got == promised

## Release notes (Markdown) as a label shows them: no marks, bullets, and lines joined that were only
## wrapped in the file.
static func plain_notes(md: String) -> String:
	var out: PackedStringArray = []
	for raw: String in md.strip_edges().replace("\r", "").split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("#"):
			line = line.lstrip("#").strip_edges()
		elif line.begins_with("- ") or line.begins_with("* "):
			line = "•  " + line.substr(2).strip_edges()
		elif not line.is_empty() and not out.is_empty() and not out[-1].is_empty():
			out[-1] += " " + line
			continue
		out.append(line)
	return "\n".join(out).replace("*", "").replace("`", "")

## Open Android's install prompt for a downloaded APK.
static func install(path: String) -> Error:
	return OS.shell_open(ProjectSettings.globalize_path(path))
