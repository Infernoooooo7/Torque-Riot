extends CanvasLayer
## Autoload "Transition" (owner, 0.10.3): smooth screen changes. Fade to dark, swap the scene, fade back
## while the new screen's content glides in (Screen.ENTER_TIME). Blocks taps while covered.

const OUT_TIME := 0.16  ## s to dark
const IN_TIME := 0.24  ## s back
const COVER := Color(0.02, 0.02, 0.03)

var _cover: ColorRect
var _tween: Tween
var busy: bool = false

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
	await fade(1.0).finished
	get_tree().change_scene_to_file(scene_path)
	await get_tree().process_frame
	fade(0.0)
	busy = false
