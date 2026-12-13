extends Screen
## Garage (SPEC §9): driver name, paint, hood decal and horn. Saved to user:// (Prefs "profile"),
## sent with the player over LAN and shown on the kart in every match. A turntable preview shows
## the choice live.

const TURN_SPEED := 0.6  ## rad/s
const PREVIEW_SIZE := Vector2i(560, 360)

var preview: KartVisual
var name_field: LineEdit
var _pivot: Node3D

func _init() -> void:
	title_text = "Garage"
	back_target = MENU

func build() -> void:
	var g := Prefs.GARAGE
	var row := UiKit.hbox(body)
	var controls := VBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(controls)
	row.add_child(_preview_box())
	name_field = LineEdit.new()
	name_field.name = "NameField"
	name_field.placeholder_text = "Driver name"
	name_field.text = Prefs.driver_name()
	name_field.max_length = g.max_name_length
	name_field.custom_minimum_size = Vector2(320, 56)
	name_field.text_changed.connect(func(t: String) -> void: Prefs.set_value("profile", "name", t.strip_edges()))
	UiKit.row(controls, "Driver name", name_field, "NameRow")
	var paint := UiKit.options(g.paint_names, int(Prefs.get_value("profile", "paint")), func(i: int) -> void: _pick("paint", i))
	paint.name = "Paint"
	for i in g.paints.size():
		paint.set_item_icon(i, _swatch(g.paints[i]))
	UiKit.row(controls, "Paint", paint)
	var decal := UiKit.options(g.decal_names, int(Prefs.get_value("profile", "decal")), func(i: int) -> void: _pick("decal", i))
	decal.name = "Decal"
	UiKit.row(controls, "Hood decal", decal)
	var horn := UiKit.options(g.horn_names, int(Prefs.get_value("profile", "horn")), func(i: int) -> void:
		_pick("horn", i)
		test_horn())
	horn.name = "Horn"
	UiKit.row(controls, "Horn (plays when you smash someone)", horn)
	var test := UiKit.button(controls, "Test horn", test_horn, "TestHorn")
	test.custom_minimum_size.x = 240
	_refresh_preview()

func _pick(key: String, i: int) -> void:
	Prefs.set_value("profile", key, i)
	_refresh_preview()

func test_horn() -> void:
	Audio.play_ui(Prefs.GARAGE.horn(int(Prefs.get_value("profile", "horn"))))

func _refresh_preview() -> void:
	if preview != null:
		preview.apply_look(Prefs.look(), 6)

func _preview_box() -> Control:
	var c := SubViewportContainer.new()
	c.name = "Preview"
	c.stretch = true
	c.custom_minimum_size = Vector2(PREVIEW_SIZE)
	var vp := SubViewport.new()
	vp.size = PREVIEW_SIZE
	vp.own_world_3d = true
	vp.transparent_bg = true
	c.add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.35, 0.4, 0.5)
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.environment = e
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-40, 30, 0)
	key.light_energy = 1.4
	vp.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-2, 1.5, 2)
	rim.light_color = Color(1.0, 0.6, 0.25)
	rim.light_energy = 2.0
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
