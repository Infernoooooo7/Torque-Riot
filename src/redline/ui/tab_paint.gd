class_name RedlinePaintTab
extends RedlineTab
## Paint: ready-made colours or any colour from three strips, for the car or for the pattern on it; the
## pattern and the finish in two rows under the car. Shown at once, saved for this car.

const PANEL_W := 472.0
const SWATCH := Vector2(62, 52)
const COLUMNS := 6
const PICK_H := 52.0  ## the pattern and finish buttons
const COLORS: Array[Color] = [Color("c8102e"), Color("e8590c"), Color("f3b61f"), Color("cfe000"), Color("1f8a4c"), Color("0fa3b1"),
	Color("1f6fe0"), Color("12224f"), Color("5b2a86"), Color("d4327c"), Color("8c1c3a"), Color("6b4326"),
	Color("f2f2ef"), Color("b8c0c8"), Color("7a7f87"), Color("3a3f47"), Color("111318"), Color("b08d57")]

var strips: Array[RedlineColorStrip] = []  ## hue, richness, brightness
var _swatches: Array[Button] = []
var _color: Color  ## the one being mixed
var _style: Dictionary  ## RedlineLivery's keys
var _second: bool = false  ## the strips mix the pattern's colour, not the car's
var _which: Array[Button] = []
var _patterns: Array[Button] = []
var _finishes: Array[Button] = []
var _save_in: float = -1.0
const SAVE_AFTER_S := 0.4  ## dragging a strip saves when the thumb rests, not on every step

func view() -> Array:
	return [-48.0, 9.0, 8.4, Vector2(0.34, -0.12)]  # above the two rows

func build() -> void:
	_color = RedlineProfile.paint(RedlineProfile.selected)
	_style = RedlineProfile.style(RedlineProfile.selected)
	var v := side_panel(PANEL_W)
	var head := row(v)
	for i in 2:
		var b := button(head, ["Car", "Pattern"][i], ["Main", "Second"][i], mix.bind(i == 1), "RlTabButton", Vector2(0, 52))
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_which.append(b)
	button(head, "Factory", "Factory", factory, "RlButton", Vector2(120, 52))
	var grid := GridContainer.new()
	grid.name = "Swatches"
	grid.columns = COLUMNS
	v.add_child(grid)
	for i in COLORS.size():
		var b := card(grid, "Swatch_%d" % i, SWATCH, false, choose.bind(COLORS[i]))
		var fill := ColorRect.new()
		fill.color = COLORS[i]
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
		b.add_child(fill)
		_swatches.append(b)
	for i in 3:
		var h := row(v)
		text(h, ["Colour", "Richness", "Brightness"][i], "RlDimLabel").custom_minimum_size.x = 92
		var s := RedlineColorStrip.new()
		s.name = ["Hue", "Richness", "Brightness"][i]
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_EXPAND_FILL
		h.size_flags_vertical = Control.SIZE_EXPAND_FILL
		h.add_child(s)
		strips.append(s)
	strips[1].color_at = func(t: float) -> Color: return Color.from_hsv(strips[0].value, t, maxf(0.35, strips[2].value))
	strips[2].color_at = func(t: float) -> Color: return Color.from_hsv(strips[0].value, strips[1].value, t)
	_set_strips()
	for s in strips:
		s.value_changed.connect(func(_v: float) -> void: _from_strips())
	var shelf := column(self)
	shelf.name = "Shelf"
	shelf.set_anchors_preset(Control.PRESET_BOTTOM_WIDE, true)
	shelf.offset_left = PANEL_W + GAP
	shelf.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_patterns = _choices(shelf, "Livery_", RedlineLivery.RULES.patterns, RedlineLivery.RULES.pattern_names, "livery")
	_finishes = _choices(shelf, "Finish_", RedlineLivery.RULES.finishes, RedlineLivery.RULES.finish_names, "finish")

func _choices(parent: Control, prefix: String, ids: Array[String], names: Array[String], key: String) -> Array[Button]:
	var out: Array[Button] = []
	var h := row(parent)
	for i in ids.size():
		var b := button(h, names[i], prefix + ids[i], dress.bind(key, ids[i]), "RlTabButton", Vector2(0, PICK_H))
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		out.append(b)
	return out

## Put on a pattern ("livery") or a finish.
func dress(key: String, id: String) -> void:
	Audio.play_ui("ui_confirm")
	_style[key] = id
	_apply()
	_save()

## What the swatches and strips colour from now on: the pattern, or the car itself.
func mix(second: bool) -> void:
	Audio.play_ui("ui_tick")
	if _save_in > 0.0:
		_save()
	_second = second
	_color = Color.html(_style["second"]) if second else RedlineProfile.paint(RedlineProfile.selected)
	_set_strips()
	refresh()

## As the car was delivered.
func factory() -> void:
	_second = false
	_style = RedlineLivery.clean({})
	choose(RedlineCars.car(RedlineProfile.selected).default_paint)

func _set_strips() -> void:
	var hsv: Array[float] = [_color.h, _color.s, _color.v]
	for i in 3:
		strips[i].set_value_no_signal(hsv[i])
		strips[i].queue_redraw()

func choose(c: Color) -> void:
	Audio.play_ui("ui_confirm")
	_color = c
	_set_strips()
	_apply()
	_save()

func _from_strips() -> void:
	_color = Color.from_hsv(strips[0].value, strips[1].value, strips[2].value)
	for s in strips:
		s.queue_redraw()
	_apply()
	_save_in = SAVE_AFTER_S

func _apply() -> void:
	var look := RedlineProfile.look(RedlineProfile.selected)
	if _second:
		_style["second"] = _color.to_html(false)
	else:
		look["paint"] = _color.to_html(false)
	look.merge(_style, true)
	hub.showroom.set_look(look)
	refresh()

func _save() -> void:
	_save_in = -1.0
	if not _second:
		RedlineProfile.set_paint(RedlineProfile.selected, _color)
	RedlineProfile.set_style(RedlineProfile.selected, _style)

func _process(delta: float) -> void:
	if _save_in > 0.0:
		_save_in -= delta
		if _save_in <= 0.0:
			_save()

func _exit_tree() -> void:
	if _save_in > 0.0:
		_save()

func refresh() -> void:
	for i in _swatches.size():
		_swatches[i].set_pressed_no_signal(COLORS[i].to_html(false) == _color.to_html(false))
	for i in 2:
		_which[i].set_pressed_no_signal(_second == (i == 1))
	for i in _patterns.size():
		_patterns[i].set_pressed_no_signal(RedlineLivery.RULES.patterns[i] == _style["livery"])
	for i in _finishes.size():
		_finishes[i].set_pressed_no_signal(RedlineLivery.RULES.finishes[i] == _style["finish"])
