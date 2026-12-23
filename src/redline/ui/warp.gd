class_name RedlineWarp
extends Control
## The moment between two worlds of a Free Ride: a tunnel of light closes round the old one, the next
## world's name stands in it while the scene is swapped, and it opens onto the new road.

const CLOSE_S := 0.35
const HOLD_S := 0.55  ## the name can be read
const LOW := 28.0  ## UI units under the words
const OPEN_S := 0.55
const SHADER := "res://src/redline/fx/shaders/warp.gdshader"

enum Phase { CLOSE, HOLD, OPEN }

var phase: Phase = Phase.CLOSE
var _t: float = 0.0
var _age: float = 0.0
var _mat := ShaderMaterial.new()
var _words: VBoxContainer
var _still: bool = false

static func make(def: RedlineTrackDef, kicker: String, glow: Color) -> RedlineWarp:
	var w := RedlineWarp.new()
	w.name = "Warp"
	w.process_mode = Node.PROCESS_MODE_ALWAYS
	w.mouse_filter = Control.MOUSE_FILTER_STOP
	w.theme = load("res://ui/theme.tres")
	w._mat.shader = load(SHADER)
	w._mat.set_shader_parameter("picture", MenuArt.pic("rl_" + str(def.id)))
	w._mat.set_shader_parameter("glow", glow)
	var pane := ColorRect.new()
	pane.material = w._mat
	pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.set_anchors_preset(Control.PRESET_FULL_RECT)
	w.add_child(pane)
	w._words = VBoxContainer.new()
	w._words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	w._words.alignment = BoxContainer.ALIGNMENT_END
	w._words.set_anchors_preset(Control.PRESET_FULL_RECT)
	w._words.offset_bottom = -LOW
	w.add_child(w._words)
	for e: Array in [[def.display_name.to_upper(), "RaceBigLabel"], [kicker.to_upper(), "RaceNoticeLabel"]]:
		var l := RedlineTab.text(w._words, e[0], e[1])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return w

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_still = Prefs.reduced_motion()
	_words.modulate.a = 0.0
	_process(0.0)

func closed() -> bool:
	return phase == Phase.HOLD

func read() -> bool:
	return phase == Phase.HOLD and _t >= HOLD_S

func open_up() -> void:
	phase = Phase.OPEN
	_t = 0.0

func gone() -> bool:
	return phase == Phase.OPEN and _t >= OPEN_S

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)  # swapping the scene takes a long frame: the picture waits, it doesn't jump
	_t += delta
	_age += 0.0 if _still else delta
	if phase == Phase.CLOSE and _t >= CLOSE_S:
		phase = Phase.HOLD
		_t = 0.0
	_mat.set_shader_parameter("age", _age)
	_mat.set_shader_parameter("aspect", Vector2(size.x / maxf(1.0, size.y), 1.0))
	if _still:  # no tunnel rushing at you: it fades
		_mat.set_shader_parameter("cover", 1.0)
		modulate.a = clampf(_t / CLOSE_S, 0.0, 1.0) if phase == Phase.CLOSE else (1.0 - clampf(_t / OPEN_S, 0.0, 1.0) if phase == Phase.OPEN else 1.0)
		_words.modulate.a = 1.0
		return
	_mat.set_shader_parameter("cover", ease(clampf(_t / CLOSE_S, 0.0, 1.0), 0.6) if phase == Phase.CLOSE else 1.0)
	_mat.set_shader_parameter("open", ease(clampf(_t / OPEN_S, 0.0, 1.0), 2.0) if phase == Phase.OPEN else 0.0)
	_words.modulate.a = move_toward(_words.modulate.a, 1.0 if phase == Phase.HOLD else 0.0, delta * 6.0)
