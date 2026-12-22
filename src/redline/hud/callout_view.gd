class_name RedlineCalloutView
extends Control
## Draws RedlineCallouts: up to a few rows, newest on top, each with the nitro it earned; the combo count
## beside them. Labels are made once; text changes only when a number does.

const ROW_H := 44.0
const POP := 1.08  ## docs/UI_STYLE.md: nothing scales further
const POP_S := 0.18
const FADE_S := 0.35

var callouts: RedlineCallouts
var rows: Array[HBoxContainer] = []
var combo_label: Label
var _names: Array[Label] = []
var _earned: Array[Label] = []
var _pops: Array[int] = []
var _pop_left: Array[float] = []
var _kinds: Array[StringName] = []

func setup(p_callouts: RedlineCallouts) -> void:
	name = "Callouts"
	callouts = p_callouts
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in callouts.tuning.callout_rows:
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(h)
		var n := Label.new()
		n.theme_type_variation = "RaceCalloutLabel"
		h.add_child(n)
		var e := Label.new()
		e.theme_type_variation = "RaceNitroLabel"
		h.add_child(e)
		rows.append(h)
		_names.append(n)
		_earned.append(e)
		_pops.append(-1)
		_pop_left.append(0.0)
		_kinds.append(&"")
		h.visible = false
	combo_label = Label.new()
	combo_label.theme_type_variation = "RaceNitroLabel"
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(combo_label)
	resized.connect(_place)

func _place() -> void:
	for i in rows.size():
		rows[i].size = Vector2(size.x, ROW_H)
		rows[i].pivot_offset = rows[i].size * 0.5

func _process(delta: float) -> void:
	if callouts == null:
		return
	var shown := 0
	for i in rows.size():
		var on := i < callouts.entries.size()
		rows[i].visible = on
		if not on:
			_kinds[i] = &""
			continue
		shown += 1
		var e := callouts.entries[i]
		_write(_names[i], RedlineCallouts.text(e))
		_write(_earned[i], "+%d%%" % roundi(e.nitro * 100.0) if e.nitro >= 0.005 else "")
		if _kinds[i] != e.kind or _pops[i] != e.pops:
			_kinds[i] = e.kind
			_pops[i] = e.pops
			_pop_left[i] = POP_S if not Prefs.reduced_motion() else 0.0
		_pop_left[i] = maxf(0.0, _pop_left[i] - delta)
		rows[i].scale = Vector2.ONE * lerpf(1.0, POP, _pop_left[i] / POP_S) * (1.0 if i == 0 else 0.8)
		rows[i].position = Vector2(0.0, ROW_H * i)
		rows[i].modulate.a = (1.0 if e.live else clampf(e.left / FADE_S, 0.0, 1.0)) * (1.0 if i == 0 else 0.75)
	combo_label.visible = callouts.combo > 2 and shown > 0
	if combo_label.visible:
		_write(combo_label, "COMBO x%d" % callouts.combo)
		combo_label.size.x = size.x
		combo_label.position = Vector2(0.0, ROW_H * shown)

static func _write(l: Label, t: String) -> void:
	if l.text != t:
		l.text = t
