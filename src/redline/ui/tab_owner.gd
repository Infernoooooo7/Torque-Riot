class_name RedlineOwnerTab
extends RedlineTab
## The owner's page: set up a login with the owner key, sign in, and the tools that only work while
## signed in (RedlineAdmin, RedlineProfile's owner save). Typed secrets stay in the fields, are
## cleared after every try and are never logged.

const PANEL_W := 540.0
const TOOLS_W := 400.0
const FIELD_H := 50.0
const LABEL_W := 176.0
const CREDIT_STEP := 1000
const CONFIRM_S := 5.0

const SETUP_FIELDS: Array = [["Key", "Owner key"], ["Login", "Login name"], ["Password", "New password"], ["Again", "Password again"]]
const SIGN_IN_FIELDS: Array = [["Login", "Login name"], ["Password", "Password"]]
const CHANGE_FIELDS: Array = [["Login", "Login name"], ["Old", "Old password"], ["Password", "New password"], ["Again", "Password again"]]

var mode: String = ""  ## setup | sign_in | change | tools
var fields: Dictionary = {}
var _panel: PanelContainer
var _message: Label
var _submit: Button
var _reset: Button
var _credits: SpinBox
var _sliders: Dictionary = {}
var _confirm_left: float = 0.0
var _waiting: bool = false

func view() -> Array:
	return [-40.0, 9.0, 9.4, Vector2(0.36, 0.02)] if mode != "tools" else [-36.0, 9.0, 9.6, Vector2(0.02, 0.02)]

func build() -> void:
	open("tools" if RedlineAdmin.signed_in() else ("sign_in" if RedlineAdmin.is_set_up() else "setup"))

func open(p_mode: String) -> void:
	mode = p_mode
	fields.clear()
	_sliders.clear()
	_message = null
	_submit = null
	_reset = null
	_credits = null
	for c in get_children():
		remove_child(c)
		c.queue_free()
	match mode:
		"tools": _tools()
		"sign_in": _form("Owner sign in", "", SIGN_IN_FIELDS, "Sign in")
		"change": _form("Change password", "", CHANGE_FIELDS, "Save new password")
		_: _form("Set up owner login", "Type the owner key once, then choose a login for this phone.", SETUP_FIELDS, "Save and sign in")
	if is_inside_tree():
		var v := view()
		hub.showroom.frame(v[0], v[1], v[2], v[3])
		hub.refresh()
		hub.rechain()

# ------------------------------------------------------------------ forms

func _form(title: String, note: String, list: Array, submit: String) -> void:
	var v := side_panel(PANEL_W, false, "Form")
	_panel = v.get_parent()
	var head := row(v)
	text(head, title, "RlBigLabel", "FormTitle").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle(head, "Show typing", "Show", false, func(on: bool) -> void:
		for k: String in fields:
			if k != "Login":
				(fields[k] as LineEdit).secret = not on)
	if not note.is_empty():
		text(v, note, "RlDimLabel", "", true)
	for f: Array in list:
		var h := row(v)
		var l := text(h, f[1], "RlTextLabel")
		l.custom_minimum_size.x = LABEL_W
		var e := LineEdit.new()
		e.name = f[0]
		e.custom_minimum_size = Vector2(0, FIELD_H)
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		e.max_length = RedlineAdmin.FIELD_MAX
		if f[0] != "Login":
			e.secret = true
			e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD  # no suggestions, nothing learned
		if f[0] == "Key":
			e.placeholder_text = "5 groups of 5"
		e.text_submitted.connect(func(_t: String) -> void: submit_form())
		h.add_child(e)
		fields[f[0]] = e
	_message = text(v, "", "RlBadLabel", "Message", true)
	spacer(v)
	var h2 := row(v)
	_submit = button(h2, submit, "Submit", submit_form, "RlPrimaryButton", Vector2(0, 60))
	_submit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if mode == "sign_in":
		button(h2, "Forgot password", "Forgot", open.bind("setup"), "RlButton", Vector2(180, 60))
	elif mode == "change" or RedlineAdmin.is_set_up():
		button(h2, "Cancel", "Cancel", open.bind("tools" if mode == "change" else "sign_in"), "RlButton", Vector2(140, 60))

func _field(id: String) -> String:
	return (fields[id] as LineEdit).text if fields.has(id) else ""

func submit_form() -> void:
	if _waiting or mode == "tools":
		return
	_waiting = true
	_submit.disabled = true
	_message.theme_type_variation = "RlTextLabel"
	_message.text = "Checking…"
	var problem := ""
	match mode:
		"sign_in": problem = await RedlineAdmin.sign_in(_field("Login"), _field("Password"))
		"change": problem = await RedlineAdmin.change_password(_field("Login"), _field("Old"), _field("Password"), _field("Again"))
		_: problem = await RedlineAdmin.set_up(_field("Key"), _field("Login"), _field("Password"), _field("Again"))
	_waiting = false
	_submit.disabled = false
	if problem.is_empty() and RedlineAdmin.signed_in():
		_clear(true)
		Audio.play_ui("ui_confirm")
		DisplayServer.virtual_keyboard_hide()
		hub.show_car(RedlineProfile.selected)
		open("tools")
		return
	Audio.play_ui("ui_error")
	_message.theme_type_variation = "RlBadLabel"
	_message.text = problem
	_clear(problem == RedlineAdmin.WRONG_LOGIN)

## Forget what was typed; a mistake in the new password keeps the long key.
func _clear(all: bool) -> void:
	for k: String in fields:
		if k != "Login" and (all or k != "Key"):
			(fields[k] as LineEdit).clear()

func _exit_tree() -> void:
	_clear(true)

func _process(delta: float) -> void:
	if _confirm_left > 0.0:
		_confirm_left -= delta
		if _confirm_left <= 0.0 and _reset != null:
			_reset.text = "Reset career"
	if _message != null and _submit != null and not _waiting:
		var left := RedlineAdmin.wait_left() if _submit.disabled or _message.text.begins_with("Too many") else 0.0
		if left > 0.0:
			_message.text = RedlineAdmin.wait_text()
			_submit.disabled = true
		elif _submit.disabled:
			_submit.disabled = false
			_message.text = ""
	if _panel != null and mode != "tools" and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		_panel.position.y = -keyboard_shift(_focused_bottom(), DisplayServer.virtual_keyboard_get_height() * get_viewport_rect().size.y / maxf(1.0, DisplayServer.window_get_size().y), get_viewport_rect().size.y)

func _focused_bottom() -> float:
	for k: String in fields:
		var f := fields[k] as LineEdit
		if f.has_focus():
			return f.global_position.y + f.size.y - _panel.position.y
	return 0.0

## How far to lift the form so the field being typed in stays above the phone's keyboard.
static func keyboard_shift(field_bottom: float, keyboard_h: float, screen_h: float) -> float:
	return maxf(0.0, field_bottom + GAP - (screen_h - keyboard_h)) if keyboard_h > 0.0 else 0.0

# ------------------------------------------------------------------ tools

func _tools() -> void:
	var car := RedlineProfile.selected
	var v := side_panel(LEVELS_W, false, "Levels")
	_panel = null
	text(v, "Parts, 0 to %d" % RedlineUpgrades.RULES.max_level, "RlBigLabel", "PartsTitle")
	var lv := RedlineProfile.levels(car)
	for i in RedlineUpgrades.RULES.ids.size():
		var id := RedlineUpgrades.RULES.ids[i]
		var h := row(v)
		h.size_flags_vertical = Control.SIZE_EXPAND_FILL
		text(h, RedlineUpgrades.RULES.names[i], "RlTextLabel").custom_minimum_size.x = 84
		var s := HSlider.new()
		s.name = "Level_" + id
		s.max_value = RedlineUpgrades.RULES.max_level
		s.step = 1.0
		s.tick_count = RedlineUpgrades.RULES.max_level + 1
		s.value = int(lv[id])
		s.custom_minimum_size = Vector2(0, 40)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_EXPAND_FILL
		h.add_child(s)
		var n := text(h, str(int(lv[id])), "RlValueLabel")
		n.custom_minimum_size.x = 20
		s.value_changed.connect(func(x: float) -> void:
			n.text = str(int(x))
			Audio.play_ui("ui_tick")
			RedlineProfile.set_level(car, id, int(x))
			hub.show_car(car))
		_sliders[id] = s
	var r := side_panel(TOOLS_W, true, "Tools")
	text(r, "Owner tools", "RlBigLabel")
	var h1 := row(r)
	for a: Array in [["Max all", "MaxAll", RedlineUpgrades.RULES.max_level], ["Reset levels", "ResetLevels", 0]]:
		button(h1, a[0], a[1], _all_levels.bind(a[2])).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle(r, "Everything unlocked", "Unlocked", RedlineProfile.unlocked(), func(on: bool) -> void:
		RedlineProfile.set_unlocked(on)
		hub.show_car(RedlineProfile.selected)
		open.call_deferred("tools"))
	for id: String in _sliders:
		(_sliders[id] as HSlider).editable = RedlineProfile.unlocked()
	var h2 := row(r)
	text(h2, "Credits", "RlTextLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_credits = SpinBox.new()
	_credits.name = "CreditsBox"
	_credits.max_value = RedlineSave.CREDITS_MAX
	_credits.step = 1.0
	_credits.custom_arrow_step = CREDIT_STEP
	_credits.rounded = true
	_credits.allow_greater = false
	_credits.value = RedlineProfile.credits
	_credits.custom_minimum_size = Vector2(220, 54)
	_credits.get_line_edit().virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_credits.value_changed.connect(func(x: float) -> void:
		RedlineProfile.set_credits(int(x))
		hub.refresh())
	h2.add_child(_credits)
	text(r, "Your earned career is kept apart. Signing out brings it back.", "RlDimLabel", "SafeNote", true)
	spacer(r)
	_reset = button(r, "Reset career", "ResetCareer", _reset_career)
	var h3 := row(r)
	button(h3, "Change password", "ChangePassword", open.bind("change")).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button(h3, "Sign out", "SignOut", _sign_out, "RlPrimaryButton", Vector2(140, ROW_H))

const LEVELS_W := 400.0

func _all_levels(level: int) -> void:
	Audio.play_ui("ui_confirm")
	for id: String in _sliders:
		(_sliders[id] as HSlider).set_value_no_signal(level)
	RedlineProfile.set_all_levels(RedlineProfile.selected, level)
	hub.show_car(RedlineProfile.selected)
	open.call_deferred("tools")

## The earned career, not the owner's: asks a second time.
func _reset_career() -> void:
	if _confirm_left <= 0.0:
		_confirm_left = CONFIRM_S
		_reset.text = "Press again to delete the earned career"
		Audio.play_ui("ui_error")
		return
	_confirm_left = 0.0
	RedlineProfile.reset_career()
	Audio.play_ui("ui_confirm")
	_reset.text = "Career reset"

func _sign_out() -> void:
	RedlineAdmin.sign_out()
	Audio.play_ui("ui_back")
	hub.show_car(RedlineProfile.selected)
	open("sign_in")
