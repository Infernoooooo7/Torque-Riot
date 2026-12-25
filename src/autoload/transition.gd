extends CanvasLayer
## Autoload "Transition" (owner, 0.10.3): smooth screen changes. Fade to dark, swap the scene, fade back
## while the new screen's content glides in (Screen.ENTER_TIME). Blocks taps while covered.

const OUT_TIME := 0.16  ## s to dark
const IN_TIME := 0.24  ## s back
const MATCH := "res://src/main/drive_test.tscn"  ## opens with the search for drivers (2.2)
const COVER := Color(0.02, 0.02, 0.03)

var _cover: ColorRect
var _tween: Tween
var busy: bool = false
var finding: Matchmaking  ## the search for drivers, while it is on the screen

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cover = ColorRect.new()
	_cover.name = "Cover"
	_cover.color = COVER
	_cover.modulate.a = 0.0
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_cover)
	get_tree().node_added.connect(TouchScroll.adopt)
	get_tree().node_added.connect(UiMotion.adopt)

func _exit_tree() -> void:
	RedlineWorldAhead.close()
	RedlineSoundBank.close()

func cover_alpha() -> float:
	return _cover.modulate.a

## Fade the cover to `alpha` (1 = dark). Returns the tween.
func fade(alpha: float) -> Tween:
	if _tween != null:
		_tween.kill()
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP if alpha > 0.0 else Control.MOUSE_FILTER_IGNORE
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN if alpha > 0.0 else Tween.EASE_OUT)
	_tween.tween_property(_cover, "modulate:a", alpha, OUT_TIME if alpha > 0.0 else IN_TIME)
	return _tween

## Change screen with a fade through dark.
func go(scene_path: String) -> void:
	if busy:
		return
	busy = true
	scene_path = BlackBox.stand_in(scene_path)
	BlackBox.at("opening " + scene_path.get_file().get_basename())
	if scene_path == MATCH and not Prefs.reduced_motion():
		await _into_match()
		busy = false
		return
	await fade(1.0).finished
	await RedlineWorldAhead.settle()  # one that Free Ride no longer needs
	GraphicsSettings.sweep_pipelines()
	get_tree().change_scene_to_file(scene_path)
	if scene_path != MATCH:
		_first_pictures(scene_path.get_file().get_basename())
	await get_tree().process_frame
	fade(0.0)
	busy = false

const FIRST_PICTURES := 20  ## frames in which a phone builds what a new page needs

## A page that ends the game does it in its first pictures: tell that apart from later (2.13.1).
func _first_pictures(page: String) -> void:
	BlackBox.at(page + ", being built")
	await get_tree().scene_changed
	var now := page + ", first pictures"
	BlackBox.at(now)
	for i in FIRST_PICTURES:
		await get_tree().process_frame
	if BlackBox.place() == now:
		BlackBox.held(page)
		BlackBox.at(page)

## Offline match: search while the track is built, show the grid, then split open onto the match, which
## has been waiting.
func _into_match() -> void:
	var tree := get_tree()
	finding = Matchmaking.new()
	add_child(finding)
	while not finding.searched():
		await tree.process_frame
	await RedlineWorldAhead.settle()
	tree.change_scene_to_file(MATCH)
	await tree.scene_changed
	var s: MatchSession = tree.current_scene.get("session") if tree.current_scene != null else null
	if s != null and not s.names.is_empty():
		var held := not tree.paused  # the first-run help may hold it already
		if held:
			tree.paused = true
		finding.meet(s)
		while not finding.grid_shown():
			await tree.process_frame
		if held:
			tree.paused = s.hud != null and s.hud.holds_match()  # the first-run help opened meanwhile
	finding.open_up()
	while not finding.gone():
		await tree.process_frame
	finding.queue_free()
	finding = null

## Free Ride: out of one world and into the next through a tunnel of light. `ready_up` sets the next match.
func warp(def: RedlineTrackDef, kicker: String, glow: Color, ready_up: Callable) -> void:
	if busy:
		return
	busy = true
	BlackBox.at("the tunnel to " + str(def.id))
	var tree := get_tree()
	var w := RedlineWarp.make(def, kicker, glow)
	add_child(w)
	while not w.closed():
		await tree.process_frame
	await RedlineWorldAhead.finish(str(def.id))  # the light keeps moving until the next world stands
	ready_up.call()
	tree.reload_current_scene()
	await tree.scene_changed
	while not w.read():
		await tree.process_frame
	w.open_up()
	while not w.gone():
		await tree.process_frame
	w.queue_free()
	busy = false

## LAN: the host's clock already runs, so a race shows its grid only while the lights count, and a battle
## just opens out of the dark.
func meet_on_lan(s: MatchSession) -> void:
	if finding != null or Prefs.reduced_motion() or s == null:
		return
	if not s.mode is RaceMode:
		_cover.modulate.a = 1.0
		fade(0.0)
		return
	finding = Matchmaking.new()
	finding.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(finding)
	var until := Time.get_ticks_msec() + int(UiMotion.rules().lan_grid_s * 1000.0)
	while Time.get_ticks_msec() < until:
		if is_instance_valid(s) and finding.cards.size() != s.names.size():  # clients hear of the cars one by one
			finding.meet(s)
		await get_tree().process_frame
	finding.open_up()
	while not finding.gone():
		await get_tree().process_frame
	finding.queue_free()
	finding = null
