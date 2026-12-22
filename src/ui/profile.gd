extends Screen
## Profile (owner, 0.10.2): your driver name, age and profile picture (a preset set drawn in code).
## Everything here is stored on this phone only; other players see just your name.

const STATS := "res://src/ui/stats_screen.tscn"
const FIELD_W := 260.0
const AGE_MAX := 99
const AVATAR_BUTTON := Vector2(116, 116)
const GRID_COLUMNS := 4

func _init() -> void:
	title_text = "Profile"
	back_target = MENU  # hotfix 0.11.5: the page had no way out

func build() -> void:
	var g := Prefs.GARAGE
	var cols := UiKit.columns(body)
	var me := UiKit.group(cols, "You")
	var pics := UiKit.group(cols, "Picture", "PictureCard")
	var name_field := LineEdit.new()
	name_field.name = "NameField"
	name_field.placeholder_text = "Driver name"
	name_field.text = Prefs.driver_name()
	name_field.max_length = g.max_name_length
	name_field.custom_minimum_size = Vector2(FIELD_W, 56)
	name_field.text_changed.connect(func(t: String) -> void: Prefs.set_value("profile", "name", t.strip_edges()))
	UiKit.row(me, "Name", name_field, "NameRow")
	var age := SpinBox.new()
	age.name = "AgeField"
	age.min_value = 0
	age.max_value = AGE_MAX
	age.value = clampi(int(Prefs.get_value("profile", "age")), 0, AGE_MAX)
	age.custom_minimum_size = Vector2(200, 56)
	age.value_changed.connect(func(v: float) -> void: Prefs.set_value("profile", "age", int(v)))
	UiKit.row(me, "Age (0 = don't say)", age, "AgeRow")
	UiKit.button(me, "Statistics and achievements", func() -> void: UiKit.go(self, STATS), "Stats", "MenuButton2").custom_minimum_size.x = 0
	var grid := GridContainer.new()
	grid.name = "Avatars"
	grid.columns = GRID_COLUMNS
	pics.add_child(grid)
	var group := ButtonGroup.new()
	var chosen := posmod(int(Prefs.get_value("profile", "avatar")), AvatarArt.COUNT)
	for i in AvatarArt.COUNT:
		var b := Button.new()
		b.name = "Avatar%d" % i
		b.icon = AvatarArt.make(i)
		b.expand_icon = true
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == chosen
		b.custom_minimum_size = AVATAR_BUTTON
		b.theme_type_variation = "AvatarButton"
		b.pressed.connect(func() -> void:
			Audio.play_ui("ui_tick")
			Prefs.set_value("profile", "avatar", i))
		grid.add_child(b)
	UiKit.note(me, "Stored only on this phone. Other players see your name, nothing else.", "PrivacyNote")
