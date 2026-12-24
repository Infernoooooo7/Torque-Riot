class_name RedlineHub
extends Screen
## REDLINE: a live 3D showroom filling the screen, with one page at a time over it. The home page (2.0.1)
## shows your car, your next race and four places to go; Back on a page returns home, and from home to
## the choice of game. The garage's three pages share a row of buttons. The shoulder buttons walk
## through the pages and dragging the free space turns the car.

const SCENE := "res://src/redline/ui/hub.tscn"
const RACE := "res://src/main/drive_test.tscn"
const HOME := "home"
const TABS: Array = [[HOME, "REDLINE"], ["career", "Career"], ["quick", "Quick Race"], ["daily", "Daily Race"], ["arcade", "Arcade"], ["garage", "Garage"], ["upgrades", "Upgrades"],
	["paint", "Paint"], ["owner", "Owner"]]
const GARAGE_PAGES: Array[String] = ["garage", "upgrades", "paint"]
const SETTINGS := "res://src/ui/settings.tscn"
const WIFI := "res://src/ui/host_join.tscn"
const TAB_H := 60.0
const SHADE_TOP := 130.0
const SHADE_BOTTOM := 120.0
const COUNT_S := 0.5  ## credits running to their new value
const STICK_DEG := 6.0  ## drag units per tick at full right stick
const STICK_DEAD := 0.2

static var open_tab: String = HOME  ## the page shown next (Rewards > Upgrade opens "upgrades")

var showroom: RedlineShowroom
var stage: Control
var tab: RedlineTab
var tab_id: String = ""
var tab_buttons: Dictionary = {}
var credits_label: Label
var owner_tag: Control
var bar: HBoxContainer  ## the garage's pages
var home_buttons: HBoxContainer  ## owner page and settings, on the home page
var car_box: HBoxContainer  ## the car you drive: class, name, rating
var _shown_credits: int = 0
var _count: Tween

func _init() -> void:
	title_text = "REDLINE"
	back_target = LAUNCH
	is_home = true
	see_through = true

func _ready() -> void:
	RedlineSound.warm()  # race sounds are made in the background while you choose
	showroom = RedlineShowroom.new()
	add_child(showroom)
	add_child(_shade(Control.PRESET_TOP_WIDE, SHADE_TOP))
	add_child(_shade(Control.PRESET_BOTTOM_WIDE, SHADE_BOTTOM))
	super._ready()
	(get_node("Backdrop") as CanvasItem).visible = false

## A dark fade along an edge, so the bright lights never run behind text.
func _shade(preset: Control.LayoutPreset, height: float) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.01, 0.01, 0.02, 0.85))
	g.set_color(1, Color(0.01, 0.01, 0.02, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 4
	tex.height = 64
	tex.fill_from = Vector2(0, 0) if preset == Control.PRESET_TOP_WIDE else Vector2(0, 1)
	tex.fill_to = Vector2(0, 1) if preset == Control.PRESET_TOP_WIDE else Vector2(0, 0)
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(preset)
	if preset == Control.PRESET_TOP_WIDE:
		r.offset_bottom = height
	else:
		r.offset_top = -height
	return r

func build() -> void:
	(header.get_node("Title") as Label).theme_type_variation = "RlTitleLabel"
	back_button.theme_type_variation = "RlButton"
	back_button.custom_minimum_size = Vector2(110, TAB_H)
	RedlineTab.spacer(header)
	car_box = RedlineTab.row(header, "MyCar")
	owner_tag = PanelContainer.new()
	owner_tag.name = "OwnerTag"
	owner_tag.theme_type_variation = "RlOwnerPanel"
	owner_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(owner_tag)
	RedlineTab.text(owner_tag, "OWNER", "RlOwnerLabel")
	var chip := PanelContainer.new()
	chip.name = "Credits"
	chip.theme_type_variation = "RlChipPanel"
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(chip)
	var h := RedlineTab.row(chip)
	RedlineGlyph.make(h, "credits", Vector2(28, 28))
	credits_label = RedlineTab.text(h, "", "RlCreditsLabel", "Amount")
	_shown_credits = RedlineProfile.credits
	home_buttons = RedlineTab.row(header, "HomeButtons")
	UiKit.icon_button(home_buttons, "key", "OwnerPage", show_tab.bind("owner"), "RlButton")
	UiKit.icon_button(home_buttons, "gear", "Settings", func() -> void: UiKit.go(self, SETTINGS), "RlButton")
	(body.get_parent() as Control).visible = false  # pages fill the screen instead of scrolling
	stage = Control.new()
	stage.name = "Stage"
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := header.get_parent()
	col.add_child(stage)
	for c: Control in [frame, col, header]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar = RedlineTab.row(col, "Tabs")
	for t: Array in TABS.filter(func(x: Array) -> bool: return GARAGE_PAGES.has(x[0])):
		var b := RedlineTab.button(bar, t[1], "Tab_" + str(t[0]), show_tab.bind(t[0]), "RlTabButton", Vector2(0, TAB_H))
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_buttons[t[0]] = b
	show_tab(open_tab if TABS.any(func(t: Array) -> bool: return t[0] == open_tab) else HOME, false)

## Room for the field being typed in: the page buttons and the car's name step aside.
func keyboard_changed(open_now: bool) -> void:
	bar.visible = not open_now and GARAGE_PAGES.has(tab_id)
	car_box.visible = not open_now and tab_id != HOME and tab_id != "daily"

func _make_tab(id: String) -> RedlineTab:
	match id:
		"quick": return RedlineQuickTab.new()
		"daily": return RedlineDailyTab.new()
		"arcade": return RedlineArcadeTab.new()
		"garage": return RedlineGarageTab.new()
		"upgrades": return RedlineUpgradeTab.new()
		"paint": return RedlinePaintTab.new()
		"owner": return RedlineOwnerTab.new()
		"career": return RedlineCareerTab.new()
	return RedlineHomeTab.new()

func show_tab(id: String, by_hand: bool = true) -> void:
	if by_hand:
		Audio.play_ui("ui_click")
	open_tab = id
	tab_id = id
	for k: String in tab_buttons:
		(tab_buttons[k] as Button).set_pressed_no_signal(k == id)
	bar.visible = GARAGE_PAGES.has(id)
	car_box.visible = id != HOME and id != "daily"  # named large at home; the daily race lends another
	home_buttons.visible = id == HOME
	(header.get_node("Title") as Label).text = "Garage" if bar.visible else str(TABS.filter(func(t: Array) -> bool: return t[0] == id)[0][1])
	back_button.text = "‹ Games" if id == HOME else "‹ Back"
	if tab != null:
		stage.remove_child(tab)
		tab.queue_free()
	tab = _make_tab(id)
	tab.name = "Page"
	tab.setup(self)
	stage.add_child(tab)
	tab.build()
	show_car(RedlineProfile.selected)
	refresh()
	var v := tab.view()
	showroom.frame(v[0], v[1], v[2], v[3])
	if by_hand:
		rechain()
		if not Prefs.reduced_motion():
			tab.modulate.a = 0.0
			tab.create_tween().tween_property(tab, "modulate:a", 1.0, ENTER_S)
			UiMotion.arrive.call_deferred(tab)

## Back from a page is the home page; from there, the choice of game.
func go_back() -> void:
	if tab_id == HOME:
		super.go_back()
		return
	Audio.play_ui("ui_back")
	show_tab(HOME, false)
	refocus()

func first_focus() -> Control:
	return tab.first_focus() if tab != null else null

## After anything changed: numbers, tag, page, focus.
func refresh() -> void:
	owner_tag.visible = RedlineAdmin.signed_in()
	for c in car_box.get_children():
		car_box.remove_child(c)
		c.queue_free()
	var spec := RedlineCars.car(RedlineProfile.selected)
	RedlineGlyph.tier(car_box, spec.tier, Vector2(30, 24))
	for part: Array in [[spec.display_name, "RlValueLabel"], ["Rating %d" % RedlineProfile.stats(RedlineProfile.selected).rating, "RlDimLabel"]]:
		RedlineTab.text(car_box, part[0], part[1]).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var to := RedlineProfile.credits
	if _count != null:
		_count.kill()
	if to == _shown_credits or not is_inside_tree() or Prefs.reduced_motion():
		_show_credits(to)
	else:
		_count = create_tween()
		_count.tween_method(_show_credits, _shown_credits, to, COUNT_S)
	tab.refresh()

func rechain() -> void:
	if is_inside_tree():
		UiKit.auto_focus(self)

func _show_credits(n: int) -> void:
	_shown_credits = n
	credits_label.text = RedlineRewards.money(n)

## Put a car on the floor (owned or not) with its saved paint and upgrades.
func show_car(id: String) -> void:
	showroom.set_look(RedlineProfile.look(id))

func start_race(pending: Dictionary) -> void:
	Audio.play_ui("ui_confirm")
	Redline.pending = pending
	Prefs.set_value("profile", "practice_mode", Redline.MODE)
	UiKit.go(self, RACE)

## Wi-Fi from here means a REDLINE race: the lobby opens with that mode chosen.
func open_wifi() -> void:
	Audio.play_ui("ui_confirm")
	Net.next_mode = Redline.MODE
	UiKit.go(self, WIFI)

func _step_tab(by: int) -> void:
	var ids := TABS.map(func(t: Array) -> String: return t[0])
	var id: String = ids[posmod(ids.find(tab_id) + by, ids.size())]
	show_tab(id)
	refocus(tab_buttons.get(id) if bar.visible else null)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		showroom.drag((event as InputEventMouseMotion).relative)
		accept_event()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.is_pressed() and top() == self:
		var b := (event as InputEventJoypadButton).button_index
		if b == JOY_BUTTON_LEFT_SHOULDER or b == JOY_BUTTON_RIGHT_SHOULDER:
			_step_tab(1 if b == JOY_BUTTON_RIGHT_SHOULDER else -1)
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)

func _process(_delta: float) -> void:
	var s := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	if absf(s) > STICK_DEAD:
		showroom.drag(Vector2(s * STICK_DEG, 0))
