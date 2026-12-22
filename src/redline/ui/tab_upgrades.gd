class_name RedlineUpgradeTab
extends RedlineTab
## Upgrades: eight parts with five levels each. Picking a part turns the car to it and shows what the
## next level changes; Upgrade fits it at once.

const LEFT_W := 452.0
const RIGHT_W := 312.0
const CARD := Vector2(196, 96)
## Where the camera goes for each part: [yaw, pitch, distance].
const VIEWS := {"engine": [-28.0, 16.0, 8.4], "turbo": [28.0, 14.0, 8.6], "gearbox": [90.0, 8.0, 8.4], "tyres": [-62.0, 5.0, 8.4],
	"brakes": [-80.0, 5.0, 8.2], "aero": [150.0, 14.0, 8.8], "nitro": [180.0, 8.0, 8.6], "weight": [-120.0, 12.0, 8.8]}
const SHIFT := Vector2(0.10, 0.04)

static var path: String = "engine"  ## the part picked last

var bars: RedlineStatBars
var _cards: Dictionary = {}
var _title: Label
var _level: Label
var _blurb: Label
var _rating: Label
var _rating_next: Label
var _buy: Button

func view() -> Array:
	var v: Array = VIEWS[path]
	return [v[0], v[1], v[2], SHIFT]

func build() -> void:
	var rules := RedlineUpgrades.RULES
	var left := side_panel(LEFT_W)
	var grid := GridContainer.new()
	grid.name = "Parts"
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(grid)
	for i in rules.ids.size():
		var id := rules.ids[i]
		var b := card(grid, "Part_" + id, CARD, id == path, pick.bind(id))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var box := inside(b, true)
		var h := row(box)
		RedlineGlyph.make(h, id, Vector2(28, 28))
		text(h, rules.names[i], "RlValueLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text(h, "", "RlDimLabel", "Cost")
		RedlineGlyph.make(box, "pips", Vector2(0, 12)).name = "Pips"
		_cards[id] = b
	var right := side_panel(RIGHT_W, true)
	var head := row(right)
	_title = text(head, "", "RlBigLabel", "PartName")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level = text(head, "", "RlDimLabel", "PartLevel")
	_blurb = text(right, "", "RlDimLabel", "PartBlurb", true)
	bars = RedlineStatBars.new()
	right.add_child(bars)
	var h2 := row(right)
	text(h2, "Rating", "RlDimLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rating = text(h2, "", "RlValueLabel", "Rating")
	_rating_next = text(h2, "", "RlGoodLabel", "RatingNext")
	spacer(right)
	_buy = button(right, "", "Buy", _upgrade, "RlPrimaryButton", Vector2(0, 60))

func pick(id: String) -> void:
	Audio.play_ui("ui_tick")
	path = id
	refresh()
	var v := view()
	hub.showroom.frame(v[0], v[1], v[2], v[3])

func refresh() -> void:
	var car := RedlineProfile.selected
	var spec := RedlineCars.car(car)
	var lv := RedlineProfile.levels(car)
	var rules := RedlineUpgrades.RULES
	var free := RedlineProfile.unlocked()
	var i := rules.ids.find(path)
	var at := int(lv[path])
	var top := at >= rules.max_level
	for id: String in _cards:
		var b := _cards[id] as Button
		b.set_pressed_no_signal(id == path)
		var l := int(lv[id])
		(b.find_child("Pips", true, false) as RedlineGlyph).set_value(l, 1 if id == path and not top else 0)
		var cost := b.find_child("Cost", true, false) as Label
		cost.text = "MAX" if l >= rules.max_level else ("FREE" if free else RedlineRewards.money(RedlineProfile.upgrade_cost(car, id)))
		cost.theme_type_variation = "RlGoodLabel" if l < rules.max_level and RedlineProfile.can_upgrade(car, id) else "RlDimLabel"
	_title.text = rules.names[i]
	_blurb.text = rules.blurbs[i]
	var now := RedlineProfile.stats(car)
	var next: RedlineStats = null
	if not top:
		var up := lv.duplicate()
		up[path] = at + 1
		next = RedlineUpgrades.stats(spec, up)
	bars.show_stats(now, next)
	_rating.text = str(now.rating)
	_rating_next.text = "> %d" % next.rating if next != null else ""
	var cost_now := RedlineProfile.upgrade_cost(car, path)
	var short := cost_now - RedlineProfile.credits
	_buy.disabled = top or short > 0
	_level.text = "Level %d of %d" % [at, rules.max_level]
	if top:
		_buy.text = "Fully upgraded"
	elif free:
		_buy.text = "Upgrade free"
	else:
		_buy.text = "Upgrade  %s" % RedlineRewards.money(cost_now) if short <= 0 else "%s more needed" % RedlineRewards.money(short)

func _upgrade() -> void:
	var car := RedlineProfile.selected
	var ok := RedlineProfile.upgrade(car, path)
	Audio.play_ui("ui_confirm" if ok else "ui_error")
	if not ok:
		return
	hub.show_car(car)
	hub.refresh()
	var b := _cards[path] as Button
	if not Prefs.reduced_motion():  # the part lights up
		b.self_modulate = Color(2.2, 1.6, 1.6)
		b.create_tween().tween_property(b, "self_modulate", Color.WHITE, 0.4)
