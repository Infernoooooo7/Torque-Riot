class_name RedlinePaintTab
extends RedlineTab
## Paint: ready-made colours or any colour from three strips. Shown at once, saved for this car.

const PANEL_W := 452.0
const SWATCH := Vector2(62, 52)
const COLUMNS := 6
const COLORS: Array[Color] = [Color("c8102e"), Color("e8590c"), Color("f3b61f"), Color("cfe000"), Color("1f8a4c"), Color("0fa3b1"),
	Color("1f6fe0"), Color("12224f"), Color("5b2a86"), Color("d4327c"), Color("8c1c3a"), Color("6b4326"),
	Color("f2f2ef"), Color("b8c0c8"), Color("7a7f87"), Color("3a3f47"), Color("111318"), Color("b08d57")]

var strips: Array[RedlineColorStrip] = []  ## hue, richness, brightness
var _swatches: Array[Button] = []
var _color: Color
var _save_in: float = -1.0
const SAVE_AFTER_S := 0.4  ## dragging a strip saves when the thumb rests, not on every step

func view() -> Array:
	return [-48.0, 9.0, 7.8, Vector2(0.34, 0.0)]

func build() -> void:
	_color = RedlineProfile.paint(RedlineProfile.selected)
	var v := side_panel(PANEL_W)
	var head := row(v)
	var title := text(head, RedlineCars.car(RedlineProfile.selected).display_name, "RlBigLabel", "CarName")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	button(head, "Factory", "Factory", func() -> void: choose(RedlineCars.car(RedlineProfile.selected).default_paint), "RlButton", Vector2(120, 52))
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
	look["paint"] = _color.to_html(false)
	hub.showroom.set_look(look)
	refresh()

func _save() -> void:
	_save_in = -1.0
	RedlineProfile.set_paint(RedlineProfile.selected, _color)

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
