extends Screen
## Garage (SPEC §9): driver name, paint, hood decal and horn. Saved to user:// (Prefs "profile"),
## sent with the player over LAN and shown on the kart in every match. A turntable preview shows
## the choice live.

const TURN_SPEED := 0.6  ## rad/s
const PREVIEW_SIZE := Vector2i(560, 360)
const SHOW_W := 560.0
const SMALL := Vector2(200, 56)

var preview: KartVisual
var tagline: Label
var sound_row: HBoxContainer
var sound_status: Label
var name_field: LineEdit
var _pivot: Node3D
var _car: OptionButton

func _init() -> void:
	title_text = "Garage"
	back_target = MENU

func build() -> void:
	var g := Prefs.GARAGE
	var side := UiKit.rail(self)
	side.get_parent().move_child(side, 1)  # the car on the right, in view while the choices scroll
	side.name = "Showroom"
	side.custom_minimum_size.x = SHOW_W
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(_preview_box())
	var car_card := UiKit.group(body, "Car")
	var paint_card := UiKit.group(body, "Look")
	var sound_card := UiKit.group(body, "Horn")
	var me := UiKit.group(body, "Driver")
	name_field = LineEdit.new()
	name_field.name = "NameField"
	name_field.placeholder_text = "Driver name"
	name_field.text = Prefs.driver_name()
	name_field.max_length = g.max_name_length
	name_field.custom_minimum_size = Vector2(300, 56)
	name_field.text_changed.connect(func(t: String) -> void: Prefs.set_value("profile", "name", t.strip_edges()))
	UiKit.row(me, "Name", name_field, "NameRow")
	var cars := Prefs.GARAGE.CARS
	var shelf := UiKit.hbox(side)
	shelf.name = "CarShelf"
	_arrow(shelf, "‹", "PrevCar", -1)
	_car = UiKit.options(cars.names, int(Prefs.get_value("profile", "car")), func(i: int) -> void:
		_pick("car", i)
		tagline.text = car_tagline(i)
		_refresh_sound_row()
		hear_engine())
	_car.name = "Car"
	_car.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shelf.add_child(_car)
	_arrow(shelf, "›", "NextCar", 1)
	tagline = UiKit.note(car_card, car_tagline(int(Prefs.get_value("profile", "car"))), "Tagline")
	UiKit.button(car_card, "Hear engine", hear_engine, "HearEngine", "MenuButton2").custom_minimum_size = SMALL
	var paint := UiKit.options(g.paint_names, int(Prefs.get_value("profile", "paint")), func(i: int) -> void: _pick("paint", i))
	paint.name = "Paint"
	for i in g.paints.size():
		paint.set_item_icon(i, _swatch(g.paints[i]))
	UiKit.row(paint_card, "Paint", paint)
	var finish := UiKit.options(g.finish_names, int(Prefs.get_value("profile", "finish")), func(i: int) -> void: _pick("finish", i))
	finish.name = "Finish"
	UiKit.row(paint_card, "Finish", finish)
	var rims := UiKit.options(g.rim_names, int(Prefs.get_value("profile", "rim")), func(i: int) -> void: _pick("rim", i))
	rims.name = "Rims"
	UiKit.row(paint_card, "Rims", rims)
	var cal := UiKit.options(g.caliper_names, int(Prefs.get_value("profile", "caliper")), func(i: int) -> void: _pick("caliper", i))
	cal.name = "Calipers"
	for i in range(1, g.caliper_colors.size()):
		cal.set_item_icon(i, _swatch(g.caliper_colors[i]))
	UiKit.row(paint_card, "Brake calipers", cal)
	var decal := UiKit.options(g.decal_names, int(Prefs.get_value("profile", "decal")), func(i: int) -> void: _pick("decal", i))
	decal.name = "Decal"
	UiKit.row(paint_card, "Hood decal", decal)
	var horn := UiKit.options(g.horn_names, int(Prefs.get_value("profile", "horn")), func(i: int) -> void:
		_pick("horn", i)
		test_horn())
	horn.name = "Horn"
	UiKit.row(sound_card, "Plays when you smash someone", horn)
	var test := UiKit.button(sound_card, "Test horn", test_horn, "TestHorn", "MenuButton2")
	test.custom_minimum_size = SMALL
	# Meme car: hear the shout, or use your own sound file instead.
	sound_row = UiKit.hbox(car_card)
	sound_row.name = "LetsGoRow"
	UiKit.button(sound_row, "Hear LET'S GO!", func() -> void: Audio.play_ui_stream(Audio.lets_go_stream()), "HearLetsGo", "MenuButton2").custom_minimum_size = SMALL
	UiKit.button(sound_row, "Use my own sound…", pick_custom_sound, "CustomSound", "MenuButton2").custom_minimum_size = SMALL
	UiKit.button(sound_row, "Built-in", func() -> void:
		Audio.set_custom_lets_go("")
		sound_status.text = "Using the built-in shout", "ResetSound", "MenuButton2").custom_minimum_size = Vector2(130, SMALL.y)
	sound_status = UiKit.note(car_card, "Using your own sound" if Audio.has_custom_lets_go() else "Using the built-in shout",
		"SoundStatus")
	_refresh_sound_row()
	_refresh_preview()

## The next car along (or back), round and round.
func step_car(by: int) -> void:
	_car.select(posmod(_car.selected + by, _car.item_count))
	_car.item_selected.emit(_car.selected)

func _arrow(shelf: Control, text: String, id: String, by: int) -> void:
	RedlineTab.button(shelf, text, id, step_car.bind(by), "MenuArrowButton", Vector2(Picker.ARROW, Picker.PLAIN_H))

func _pick(key: String, i: int) -> void:
	Prefs.set_value("profile", key, i)
	_refresh_preview()

func _refresh_sound_row() -> void:
	var roster := Prefs.GARAGE.CARS
	var on := roster.lets_go[posmod(int(Prefs.get_value("profile", "car")), roster.count())]
	if sound_row != null:
		sound_row.visible = on
		sound_status.visible = on
		if is_inside_tree():
			UiKit.auto_focus(self)

## Native file picker (Android: the system's document picker) for an .ogg / .mp3 / .wav.
func pick_custom_sound() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.filters = PackedStringArray(["*.ogg, *.mp3, *.wav ; Sound files"])
	fd.file_selected.connect(func(path: String) -> void:
		use_custom_sound(path)
		fd.queue_free())
	fd.canceled.connect(fd.queue_free)
	add_child(fd)
	fd.popup_centered_ratio(0.8)

func use_custom_sound(path: String) -> void:
	var err := Audio.set_custom_lets_go(path)
	sound_status.text = "Using your own sound: %s" % path.get_file() if err == OK else \
		"Couldn't use that file (%s). Pick an .ogg, .mp3 or .wav." % error_string(err)
	if err == OK:
		Audio.play_ui_stream(Audio.lets_go_stream())

## The car's tagline and its engine (1.0.12: every car has its own).
static func car_tagline(i: int) -> String:
	var cars := Prefs.GARAGE.CARS
	return "%s · %s" % [cars.taglines[posmod(i, cars.count())], EngineSound.voice_for(i).display_name]

## A blip of the chosen car's engine.
func hear_engine() -> void:
	Audio.play_ui_stream(EngineSound.rev_clip(EngineSound.voice_for(int(Prefs.get_value("profile", "car")))))

func test_horn() -> void:
	Audio.play_ui(Prefs.GARAGE.horn(int(Prefs.get_value("profile", "horn"))))

func _refresh_preview() -> void:
	if preview != null:
		preview.apply_look(Prefs.look(), 6)

## The car gives its space to the typing page.
func keyboard_changed(open_now: bool) -> void:
	(find_child("Showroom", true, false) as Control).visible = not open_now

func _preview_box() -> Control:
	var c := SubViewportContainer.new()
	c.name = "Preview"
	c.stretch = true
	c.custom_minimum_size = Vector2(0, PREVIEW_SIZE.y)
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vp := SubViewport.new()
	vp.size = PREVIEW_SIZE
	vp.own_world_3d = true
	vp.transparent_bg = true
	c.add_child(vp)
	GraphicsSettings.tune_menu_view(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = MenuBackdrop.SKY
	e.sky = Sky.new()
	e.sky.sky_material = sky_mat
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.6, 0.66)
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.3
	env.environment = e
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-40, 30, 0)
	key.light_energy = 3.0
	vp.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-2, 1.5, 2)
	rim.light_color = Color(1.0, 0.6, 0.25)
	rim.light_energy = 5.0
	vp.add_child(rim)
	_pivot = Node3D.new()
	vp.add_child(_pivot)
	preview = KartVisual.new()
	preview.name = "KartPreview"
	_pivot.add_child(preview)
	preview.setup_preview()
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 3.4)
	cam.rotation_degrees = Vector3(-18, 0, 0)
	cam.fov = 45.0
	vp.add_child(cam)
	return c

func _process(delta: float) -> void:
	if _pivot != null:
		_pivot.rotate_y(TURN_SPEED * delta)

static func _swatch(c: Color) -> ImageTexture:
	var img := Image.create(28, 28, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)
