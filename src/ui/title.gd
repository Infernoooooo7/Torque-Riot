extends Screen
## Title screen (SPEC §9): the harbor yard at night behind the logo — slow camera orbit, rain —
## tagline, build info, "Tap to start" (any key / button too).

const NEXT := "res://src/ui/main_menu.tscn"
const ARENA := preload("res://src/arena/greybox_arena.tscn")
const ORBIT_RADIUS := 46.0
const ORBIT_HEIGHT := 16.0
const ORBIT_DEG_PER_S := 3.0
const RAIN_WETNESS := 0.9

var yard: GreyboxArena
var orbit_cam: Camera3D
var _angle: float = 0.6

func _init() -> void:
	see_through = true

const SCRIM_ALPHA := 0.55  ## let the yard show through behind the logo

func _ready() -> void:
	_build_yard()
	super._ready()
	(get_node("Backdrop") as CanvasItem).self_modulate.a = SCRIM_ALPHA

## The 3D yard sits behind the menu in its own viewport.
func _build_yard() -> void:
	var c := SubViewportContainer.new()
	c.name = "Yard"
	c.stretch = true
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	c.add_child(vp)
	yard = ARENA.instantiate()
	vp.add_child(yard)
	yard.set_rain(true, RAIN_WETNESS)
	orbit_cam = Camera3D.new()
	orbit_cam.fov = 55.0
	vp.add_child(orbit_cam)
	orbit_cam.current = true
	_place_camera()

func _place_camera() -> void:
	orbit_cam.position = Vector3(sin(_angle) * ORBIT_RADIUS, ORBIT_HEIGHT, cos(_angle) * ORBIT_RADIUS)
	orbit_cam.look_at(Vector3(0, 2, 0))

func _process(delta: float) -> void:
	if orbit_cam != null and not Prefs.reduced_motion():
		_angle += deg_to_rad(ORBIT_DEG_PER_S) * delta
		_place_camera()

func build() -> void:
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 80)
	body.add_child(spacer)
	var logo := UiKit.label(body, "TORQUE RIOT", "Logo", "TitleLabel")
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var tag := UiKit.label(body, "Scrap-kart brawls in a rain-soaked harbor. LAN only.", "Tagline", "DimLabel")
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := CenterContainer.new()
	body.add_child(row)
	UiKit.button(row, "Tap to start", start, "Start", "PrimaryButton")
	var info := UiKit.label(body, "build %s · %s" % [ProjectSettings.get_setting("application/config/version"),
		OS.get_model_name()], "Build", "DimLabel")
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func start() -> void:
	UiKit.go(self, NEXT)

func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed() \
			and not event.is_action("ui_accept"):
		get_viewport().set_input_as_handled()
		start()
