class_name RedlineRewardsScreen
extends Screen
## After a REDLINE race: your place, the credits line by line running up to the total, the event's
## stars, and what to do next. Built from a plain receipt (RedlineProfile.award), so it needs no race.

signal rematch_requested
signal menu_requested
signal lobby_requested
signal replay_requested

const LINE_S := 0.28  ## one reward line appearing
const COUNT_S := 0.9
const STAR_S := 0.3
const LEFT_W := 400.0
const NEXT_BUTTON := Vector2(0, 68)
const TABLE_ROWS := 8

## The HUD sets these when it opens the screen.
var result: Dictionary = {}  ## the race's numbers as the HUD measured them
var race_rows: Array = []
var can_rematch: bool = true
var lan: bool = false
var can_replay: bool = false
var receipt: Dictionary = {}

var _total: Label
var _balance: Label
var _tween: Tween

func _init() -> void:
	title_text = ""
	overlay = true

func build() -> void:
	back_button.visible = false  # one of the buttons below instead
	header.visible = false
	var session := RedlineRaceFlow.current()
	if receipt.is_empty() and session != null:
		receipt = RedlineRaceFlow.pay(session, result)
	(body.get_parent() as Control).visible = false
	var col := header.get_parent()
	# 2.1.1: the panels scroll when they are taller than the phone; the buttons below never leave it.
	var page := ScrollContainer.new()
	page.name = "Page"
	page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(page)
	var main := RedlineTab.row(page, "Main")
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_place_panel(main)
	_money_panel(main)
	_buttons(col)
	_animate()

func _panel(parent: Node, node_name: String, width: float) -> VBoxContainer:
	var p := PanelContainer.new()
	p.name = node_name
	p.theme_type_variation = "RlGlassPanel"
	p.custom_minimum_size.x = width
	if width == 0.0:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	return RedlineTab.column(p)

func _place_panel(parent: Node) -> void:
	var v := _panel(parent, "PlacePanel", LEFT_W)
	var e := RedlineCareer.event(str(receipt.get("event", "")))
	RedlineTab.text(v, e.title if e != null else (_arcade().title if _arcade() != null else ("LAN race" if lan else ("Daily Race" if receipt.has("daily") else "Quick Race"))), "RlKickerLabel", "RaceName")
	var finished := bool(receipt.get("finished", true))
	var place := int(receipt.get("place", 0))
	RedlineTab.text(v, str(receipt.get("place_label", RedlineRewards.ordinal(place))) if finished and place > 0 else "DNF", "RlWinLabel" if finished and place == 1 else "RlPlaceLabel", "Place")
	if _arcade() != null:
		RedlineTab.text(v, _arcade().points_text(float(receipt.get("points", 0))), "RlBigLabel", "Points")
		RedlineTab.text(v, "New best here" if bool(receipt.get("new_best", false)) else "Your best here: %s" % _arcade().best_text(int(receipt.get("best", 0))),
			"RlGoodLabel" if bool(receipt.get("new_best", false)) else "RlDimLabel", "Best")
	var stats := GridContainer.new()
	stats.name = "Numbers"
	stats.columns = 2
	v.add_child(stats)
	for r: Array in [["Time", RedlineCareer.clock(float(receipt.get("time", 0.0))), float(receipt.get("time", 0.0)) > 0.0],
			["Best lap", RedlineCareer.clock(float(receipt.get("best_lap", 0.0))), float(receipt.get("best_lap", 0.0)) > 0.0],
			["Top speed", "%d km/h" % roundi(float(receipt.get("top_speed", 0.0))), float(receipt.get("top_speed", 0.0)) > 0.0]]:
		if r[2]:
			RedlineTab.text(stats, r[0], "RlDimLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
			RedlineTab.text(stats, r[1], "RlValueLabel")
	RedlineTab.spacer(v)
	if e == null:
		_table(v)
		return
	var goals := RedlineCareer.goal_texts(e)
	for i in RedlineCareer.STARS:
		var h := RedlineTab.row(v, "Star_%d" % i)
		var won := (int(receipt.get("stars", 0)) >> i) & 1
		RedlineGlyph.make(h, "star", Vector2(34, 34), won)
		var l := RedlineTab.text(h, goals[i], "RlTextLabel" if won else "RlDimLabel", "", true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if (int(receipt.get("new_stars", 0)) >> i) & 1:
			RedlineTab.text(h, "NEW", "RlGoodLabel", "New")

func _arcade() -> RedlineArcadeDef:
	return RedlineArcade.by_id(str(receipt.get("arcade", "")))

func _table(v: VBoxContainer) -> void:
	for r: Array in race_rows.slice(0, TABLE_ROWS):
		var h := RedlineTab.row(v)
		RedlineTab.text(h, str(r[0]), "RlDimLabel").custom_minimum_size.x = 22
		RedlineTab.text(h, str(r[1]), "RlDimLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		RedlineTab.text(h, str(r[2]), "RlDimLabel")

func _money_panel(parent: Node) -> void:
	var v := _panel(parent, "MoneyPanel", 0.0)
	RedlineTab.text(v, "Credits earned", "RlKickerLabel")
	var list := RedlineTab.column(v)
	list.name = "Lines"
	for l: Array in receipt.get("lines", []):
		var h := RedlineTab.row(list)
		RedlineTab.text(h, l[0], "RlTextLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		RedlineTab.text(h, "+" + RedlineRewards.money(l[1]), "RlValueLabel")
	var total_row := RedlineTab.row(v)
	RedlineGlyph.make(total_row, "credits", Vector2(40, 40))
	_total = RedlineTab.text(total_row, RedlineRewards.money(int(receipt.get("total", 0))), "RlCarLabel", "Total")
	RedlineTab.spacer(total_row)
	_balance = RedlineTab.text(total_row, "You have %s" % RedlineRewards.money(int(receipt.get("credits_after", RedlineProfile.credits))), "RlDimLabel", "Balance")
	RedlineTab.spacer(v)
	_next_goal(v)

## One line of advice: an upgrade you can pay for, or how far the next car is.
func _next_goal(v: VBoxContainer) -> void:
	var up := RedlineProfile.suggest_upgrade()
	var car := RedlineProfile.next_car()
	if bool(receipt.get("opened_event", false)):
		RedlineTab.text(v, "New event open: %s" % RedlineCareer.event(receipt["next_event"]).title, "RlGoodLabel", "Opened")
	if car != null:
		var share := clampf(float(RedlineProfile.credits) / car.price, 0.0, 1.0)
		var h := RedlineTab.row(v)
		RedlineGlyph.tier(h, car.tier, Vector2(30, 24))
		RedlineTab.text(h, car.display_name, "RlTextLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		RedlineTab.text(h, "You can buy it now" if share >= 1.0 else "%s to go" % RedlineRewards.money(car.price - RedlineProfile.credits), "RlDimLabel", "CarGoal")
		var bar := HudBar.new()
		bar.fill = RedlineGlyph.GOLD
		bar.value = share
		bar.custom_minimum_size = Vector2(0, 12)
		v.add_child(bar)
	if not up.is_empty():
		var i := RedlineUpgrades.RULES.ids.find(up["path"])
		RedlineTab.text(v, "You can upgrade: %s for %s" % [RedlineUpgrades.RULES.names[i], RedlineRewards.money(up["cost"]) if int(up["cost"]) > 0 else "free"], "RlTextLabel", "Suggestion")

func _buttons(parent: Node) -> void:
	var h := RedlineTab.row(parent, "Buttons")
	var add := func(t: String, id: String, on: Callable, variation: String = "RlButton") -> void:
		RedlineTab.button(h, t, id, func() -> void:
			Audio.play_ui("ui_confirm")
			on.call(), variation, NEXT_BUTTON).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if lan:
		if can_rematch:
			add.call("Race again", "Again", rematch_requested.emit, "RlPrimaryButton")
			add.call("Back to lobby", "Lobby", lobby_requested.emit)
		else:
			RedlineTab.text(h, "The host starts the next race.", "RlDimLabel", "WaitHost").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add.call("Leave", "Menu", menu_requested.emit)
		return
	var next := RedlineCareer.event(str(receipt.get("next_event", "")))
	var was_event := not str(receipt.get("event", "")).is_empty()
	var can_next: bool = was_event and next != null and next.id != receipt["event"] and RedlineProfile.event_open(next) \
		and RedlineCareer.car_allowed(next, RedlineCars.car(RedlineProfile.selected))
	if can_next:
		add.call("Next: %s" % next.title, "Next", _next.bind(next), "RlPrimaryButton")
	add.call("Race again", "Again", rematch_requested.emit, "RlButton" if can_next else "RlPrimaryButton")
	if can_replay:
		add.call("Replay", "Replay", replay_requested.emit)
	add.call("Upgrade", "Upgrade", _to_hub.bind("upgrades"))
	var home: Array = ["Career", "career"] if was_event else (["Arcade", "arcade"] if _arcade() != null else (["Daily Race", "daily"] if receipt.has("daily") else ["Garage", "garage"]))
	add.call(home[0], "Hub", _to_hub.bind(home[1]))

func _next(e: RedlineEvent) -> void:
	Redline.pending = RedlineCareer.event_race(e, RedlineProfile.player_look(), randi())
	rematch_requested.emit()

func _to_hub(page: String) -> void:
	RedlineHub.open_tab = page
	menu_requested.emit()

# ------------------------------------------------------------------ motion

func _animate() -> void:
	if Prefs.reduced_motion() or not is_inside_tree():
		return
	_tween = create_tween()
	var place := find_child("Place", true, false) as Label
	place.pivot_offset = Vector2(0, place.get_minimum_size().y * 0.5)
	place.scale = Vector2.ONE * 1.35
	_tween.tween_property(place, "scale", Vector2.ONE, LINE_S).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for c: Control in find_child("Lines", true, false).get_children():
		c.modulate.a = 0.0
		_tween.tween_property(c, "modulate:a", 1.0, LINE_S)
		_tween.tween_callback(Audio.play_ui.bind("ui_tick"))
	_show_total(0)
	_tween.tween_method(_show_total, 0, int(receipt.get("total", 0)), COUNT_S).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	for i in RedlineCareer.STARS:
		if (int(receipt.get("new_stars", 0)) >> i) & 1:
			var star := find_child("Star_%d" % i, true, false).get_child(0) as Control
			star.pivot_offset = star.custom_minimum_size * 0.5
			star.scale = Vector2.ZERO
			_tween.tween_property(star, "scale", Vector2.ONE, STAR_S).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_tween.tween_callback(Audio.play_ui.bind("ui_confirm"))

func _show_total(n: int) -> void:
	_total.text = "+" + RedlineRewards.money(n)

## A tap anywhere skips the counting.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_pressed() and _tween != null and _tween.is_running():
		_tween.custom_step(60.0)

func _unhandled_input(_event: InputEvent) -> void:
	pass  # Esc is no Back here; the phone's Back gesture is (go_back)

## The phone's Back leads home, like the button. In a LAN match it does nothing: Leave is a button there.
func can_go_back() -> bool:
	return not lan and is_visible_in_tree() and top() == self

func go_back() -> void:
	Audio.play_ui("ui_back")
	(find_child("Hub", true, false) as Button).pressed.emit()
