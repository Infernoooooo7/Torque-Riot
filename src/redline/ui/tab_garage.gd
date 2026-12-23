class_name RedlineGarageTab
extends RedlineTab
## Garage: every car in a strip to flick through, its class and numbers, and Buy or Drive.

const PANEL_W := 380.0
const CARD := Vector2(186, 84)
const ARROW_W := 52.0  ## the arrows at both ends of the row: one car on or back

var shown: String = ""  ## the car on the floor
var bars: RedlineStatBars
var _name: Label
var _tagline: Label
var _rating: Label
var _tier_box: HBoxContainer
var _action: Button
var _cards: Dictionary = {}
var _strip: ScrollContainer
var _prev: Button
var _next: Button

func view() -> Array:
	return [-38.0, 8.0, 9.2, Vector2(0.32, -0.08)]  # above the row of cars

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
	_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var shelf := row(self, "Shelf")
	shelf.set_anchors_preset(Control.PRESET_BOTTOM_WIDE, true)
	shelf.offset_left = PANEL_W + GAP
	shelf.offset_top = -CARD.y
	_prev = button(shelf, "‹", "PrevCar", step.bind(-1), "RlArrowButton", Vector2(ARROW_W, CARD.y))
	shelf.add_child(_strip)
	_next = button(shelf, "›", "NextCar", step.bind(1), "RlArrowButton", Vector2(ARROW_W, CARD.y))
	var line := row(_strip)
	for c in RedlineCars.showroom():
		var id := str(c.id)
		var b := card(line, "Car_" + id, CARD, id == shown, pick.bind(id))
		var box := inside(b, true)
		text(box, c.display_name, "RlValueLabel").clip_text = true
		var state := row(box, "State")
		RedlineGlyph.tier(state, c.tier, Vector2(30, 24))
		RedlineGlyph.make(state, "lock", Vector2(20, 20))
		text(state, "", "RlDimLabel", "Price")
		_cards[id] = b
	_reveal()

## Put a car on the floor to look at; an owned one is not driven until Drive.
func pick(id: String) -> void:
	Audio.play_ui("ui_tick")
	shown = id
	hub.show_car(id)
	refresh()
	_reveal()

## The next car along (or back), stopping at both ends.
func step(by: int) -> void:
	var ids := _cards.keys()
	pick(ids[clampi(ids.find(shown) + by, 0, ids.size() - 1)])

## Bring the shown car's card into view, once the row has its size.
func _reveal() -> void:
	await get_tree().process_frame
	if is_inside_tree() and _cards.has(shown):
		_strip.ensure_control_visible(_cards[shown])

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
	_prev.disabled = shown == _cards.keys()[0]
	_next.disabled = shown == _cards.keys()[-1]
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
		(state.get_child(1) as RedlineGlyph).kind = "check" if owned_car else "lock"
		(state.get_child(1) as RedlineGlyph).tint = Color("3ddc6a") if owned_car else Color("a7aebd")
		(state.get_child(2) as Label).text = ("Driving" if id == RedlineProfile.selected else "Yours") if owned_car else RedlineRewards.money(RedlineCars.car(id).price)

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
