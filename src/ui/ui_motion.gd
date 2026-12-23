class_name UiMotion
extends Resource
## How the menus move (2.2): times and distances (data/ui_motion.tres) and the small moves every page
## shares: pieces arriving one after another, buttons giving under a thumb. Reduced motion: none of it.

@export_group("Start-up show")  ## same times as tools/audio/startup.py
@export var lamps_at: float = 0.6
@export var reveal_at: float = 0.85  ## the lights come up on the car
@export var launch_at: float = 2.2
@export var hit_at: float = 2.9  ## the two words meet
@export var part_at: float = 3.95  ## the name lifts off, the two games slide in
@export var show_s: float = 4.6
@export var show_s_reduced: float = 1.2
@export var shake: float = 26.0  ## UI units at the hit
@export var sparks: int = 70
@export_group("Finding drivers")
@export var search_s: float = 0.75  ## the least the search is seen
@export var slot_s: float = 0.11  ## between one driver found and the next
@export var flip_s: float = 0.28
@export var found_s: float = 0.65  ## the full grid stays this long
@export var lan_grid_s: float = 1.3  ## a LAN race: seen while the lights count
@export_group("Pages")
@export var stagger_s: float = 0.035
@export var arrive_s: float = 0.26
@export var arrive_scale: float = 0.93
@export var most: int = 14  ## pieces that arrive one by one; the rest are just there
@export var pop_scale: float = 0.6
@export var pop_s: float = 0.4
@export var press_scale: float = 0.955
@export var press_s: float = 0.07
@export var release_s: float = 0.22

static var _rules: UiMotion

static func rules() -> UiMotion:
	if _rules == null:
		_rules = load("res://data/ui_motion.tres") as UiMotion
	return _rules

## The cards, tiles and buttons of a page come in one after another.
static func arrive(root: Control) -> void:
	if root == null or not root.is_inside_tree() or Prefs.reduced_motion():
		return
	var r := rules()
	var list: Array[Control] = []
	_pieces(root, list)
	list.resize(mini(list.size(), r.most))
	for i in list.size():
		var c := list[i]
		c.pivot_offset_ratio = Vector2(0.5, 0.5)
		c.scale = Vector2.ONE * r.arrive_scale
		c.modulate.a = 0.0
		var t := c.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(c, "scale", Vector2.ONE, r.arrive_s).set_delay(i * r.stagger_s)
		t.tween_property(c, "modulate:a", 1.0, r.arrive_s * 0.7).set_trans(Tween.TRANS_LINEAR).set_delay(i * r.stagger_s)

## One new thing among others (a player joining the lobby).
static func pop(c: Control) -> void:
	if not is_instance_valid(c) or not c.is_inside_tree() or Prefs.reduced_motion():
		return
	var r := rules()
	c.pivot_offset_ratio = Vector2(0.5, 0.5)
	c.scale = Vector2.ONE * r.pop_scale
	c.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(c, "scale", Vector2.ONE, r.pop_s)

static func _pieces(n: Node, out: Array[Control]) -> void:
	for c in n.get_children():
		if c is Control and not (c as Control).visible:
			continue
		if c is BaseButton or c is PanelContainer:
			out.append(c)
		elif c is Control:
			_pieces(c, out)

## Every button gives a little under the thumb and springs back (Transition hooks this up).
static func adopt(n: Node) -> void:
	var b := n as BaseButton
	if b == null or b is CheckBox or b is CheckButton or b.has_meta(&"still"):
		return
	b.button_down.connect(_press.bind(b, true))
	b.button_up.connect(_press.bind(b, false))

static func _press(b: BaseButton, down: bool) -> void:
	if not b.is_inside_tree() or Prefs.reduced_motion():
		return
	var r := rules()
	b.pivot_offset_ratio = Vector2(0.5, 0.5)
	var t := b.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC if down else Tween.TRANS_BACK)
	t.tween_property(b, "scale", Vector2.ONE * (r.press_scale if down else 1.0), r.press_s if down else r.release_s)
