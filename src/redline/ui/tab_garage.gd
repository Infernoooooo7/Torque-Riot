class_name RedlineGarageTab
extends RedlineTab
## Garage: every car in a strip to flick through, its class and numbers, and Buy or Drive.

const PANEL_W := 380.0
const CARD := Vector2(168, 84)

var shown: String = ""  ## the car on the floor
var bars: RedlineStatBars
var _name: Label
var _tagline: Label
var _rating: Label
var _tier_box: HBoxContainer
var _action: Button
var _cards: Dictionary = {}
var _strip: ScrollContainer

func view() -> Array:
	return [-38.0, 8.0, 9.2, Vector2(0.32, 0.17)]

func build() -> void:
	shown = RedlineProfile.selected
	var v := side_panel(PANEL_W)
	_name = text(v, "", "RlCarLabel", "CarName")
	_tier_box = row(v)
	_tagline = text(v, "", "RlDimLabel", "Tagline", true)
	bars = RedlineStatBars.new()
	v.add_child(bars)
	spacer(v)
	_action = button(v, "", "Action", _act, "RlPrimaryButton", Vector2(0, 60))
	_strip = ScrollContainer.new()
	_strip.name = "Cars"
	_strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_strip.follow_focus = true
	_strip.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_strip.offset_left = PANEL_W + GAP
	_strip.offset_top = -CARD.y
	add_child(_strip)
	var line := row(_strip)
	for c in RedlineCars.cars():
		var id := str(c.id)
		var b := card(line, "Car_" + id, CARD, id == shown, pick.bind(id))
		var box := inside(b, true)
		var top_row := row(box)
		RedlineGlyph.tier(top_row, c.tier, Vector2(30, 24))
		text(top_row, c.display_name, "RlValueLabel").clip_text = true
		(top_row.get_child(1) as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var state := row(box, "State")
		RedlineGlyph.make(state, "lock", Vector2(20, 20))
		text(state, "", "RlDimLabel", "Price")
		_cards[id] = b

## Put a car on the floor to look at; an owned one is not driven until Drive.
func pick(id: String) -> void:
	Audio.play_ui("ui_tick")
	shown = id
	hub.show_car(id)
	refresh()
	_strip.ensure_control_visible(_cards[id])

func refresh() -> void:
	var c := RedlineCars.car(shown)
	var s := RedlineProfile.stats(shown)
	_name.text = c.display_name
	_tagline.text = c.tagline
	for n in _tier_box.get_children():
		_tier_box.remove_child(n)
		n.queue_free()
	RedlineGlyph.tier(_tier_box, c.tier)
	_rating = text(_tier_box, "Rating %d" % s.rating, "RlValueLabel", "Rating")
	_rating.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text(_tier_box, c.body_type, "RlKickerLabel", "BodyType")
	bars.show_stats(s)
	var mine := RedlineProfile.owns(shown)
	var short := c.price - RedlineProfile.credits
	_action.disabled = false
	if mine and shown == RedlineProfile.selected:
		_action.text = "Your car"
		_action.disabled = true
	elif mine:
		_action.text = "Drive this car"
	else:
		_action.text = "Buy for %s" % RedlineRewards.money(c.price)
		_action.disabled = short > 0
		if short > 0:
			_tagline.text = "You need %s more credits" % RedlineRewards.money(short)
	for id: String in _cards:
		var b := _cards[id] as Button
		b.set_pressed_no_signal(id == shown)
		var state := b.find_child("State", true, false)
		var owned_car := RedlineProfile.owns(id)
		(state.get_child(0) as RedlineGlyph).kind = "check" if owned_car else "lock"
		(state.get_child(0) as RedlineGlyph).tint = Color("3ddc6a") if owned_car else Color("a7aebd")
		(state.get_child(1) as Label).text = ("Driving" if id == RedlineProfile.selected else "Yours") if owned_car else RedlineRewards.money(RedlineCars.car(id).price)

func _act() -> void:
	var ok := RedlineProfile.select(shown) if RedlineProfile.owns(shown) else RedlineProfile.buy(shown)
	Audio.play_ui("ui_confirm" if ok else "ui_error")
	if ok:
		_rev()
	hub.refresh()
	hub.rechain()

func _rev() -> void:
	if DisplayServer.get_name() != "headless":
		Audio.play_ui_stream(EngineSound.rev_clip(load("res://data/engines/%s.tres" % RedlineCars.car(shown).engine_voice)))
