class_name PhotoMode
extends CanvasLayer
## Photo mode (post-1.0, offline only): opened from Pause > Photo. Holds the pause, owns a free
## orbit camera around the player's car (one-finger / mouse drag orbits, pinch / wheel zooms,
## clamped distance and pitch, never below the ground), and a small overlay: Exposure, Depth of
## field, Hide (tap anywhere to bring it back), Capture (PNG to user://photos without the overlay),
## Exit. Exit puts the chase camera back and resumes the match. Styled by res://ui/theme.tres.

signal exited
signal captured(path: String)

const LAYER := 20  ## above the HUD (10)
const PHOTO_DIR := "user://photos"
const FILE_PREFIX := "torque_riot_"

const MIN_DISTANCE := 2.5  ## m from the focus point
const MAX_DISTANCE := 14.0
const START_DISTANCE := 6.0
const MIN_PITCH_DEG := 4.0  ## above the horizon: the lens stays over the car's own ground
const MAX_PITCH_DEG := 80.0
const START_PITCH_DEG := 15.0
const ORBIT_DEG_PER_PX := 0.3
const WHEEL_STEP := 1.1  ## distance factor per wheel notch
const FOCUS_LIFT := 0.5  ## m above the car's origin (the body, not the tyres' contact patch)
const GROUND_CLEARANCE := 0.4  ## m kept between lens and ground / walls
const RAY_HEADROOM := 50.0  ## m above the lens the ground probe starts
const WORLD_MASK := KartCamera.WORLD_MASK
const TAP_SLOP_PX := 12.0  ## a press that moves less than this is a tap

const EV_MIN := -2.0  ## exposure slider, in stops
const EV_MAX := 2.0
const EV_STEP := 0.1
const DOF_FAR_BEHIND := 1.5  ## m behind the focus point where background blur starts
const DOF_FAR_TRANSITION := 10.0
const DOF_NEAR_AHEAD := 1.5  ## m in front of the focus point where foreground blur ends
const DOF_NEAR_TRANSITION := 1.0
const DOF_AMOUNT := 0.12
const PHOTO_FOV := 55.0  ## deg: a portrait lens, not the chase cam's speed-kicked wide angle

const TOAST_S := 3.0
const BUTTON_SIZE := Vector2(176, 64)  ## ≥ 48 dp touch targets, narrow enough for one row
const MARGIN := 20.0  ## HUD margin inside the safe area (UI_STYLE)

## Last capture this run (Settings > Copy phone report): the user:// file, and its copy in the
## shared Pictures folder ("" = none, e.g. Android 10 and older or off Android).
static var last_saved_path: String = ""
static var last_public_path: String = ""

var target: Kart
var camera: Camera3D
var overlay: Control  ## the control panel (hidden during a capture and by Hide)
var distance: float = START_DISTANCE
var yaw: float = 0.0  ## rad around the focus point
var pitch: float = deg_to_rad(START_PITCH_DEG)

var _attrs: CameraAttributesPractical
var _prev_camera: Camera3D
var _root: Control
var _toast: Label
var _toast_left: float = 0.0
var _touches: Dictionary = {}  ## index -> Vector2 (screen touches)
var _press_at: Vector2 = Vector2.ZERO
var _press_moved: float = 0.0
var _pressing: bool = false
var _capturing: bool = false
var _closing: bool = false
var _saved_msaa: int = -1  ## viewport MSAA while depth of field holds it off (-1 = not held)
var _saved_ssaa: int = 0

## Open over `world` (where the orbit camera lives) looking at `kart`. The caller has paused the
## match (Pause menu); photo mode keeps it paused until Exit.
func setup(world: Node3D, kart: Kart) -> void:
	target = kart
	layer = LAYER
	name = "PhotoMode"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_prev_camera = world.get_viewport().get_camera_3d()
	camera = Camera3D.new()
	camera.name = "PhotoCamera"
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # moved while paused
	camera.fov = PHOTO_FOV
	_attrs = CameraAttributesPractical.new()
	camera.attributes = _attrs
	world.add_child(camera)
	if _prev_camera != null:
		var off := _prev_camera.global_position - focus_point()
		if off.length() > 0.01:
			yaw = atan2(off.x, off.z)
			pitch = asin(clampf(off.normalized().y, -1.0, 1.0))
	else:
		var back := -kart.forward_dir()
		yaw = atan2(back.x, back.z)
	pitch = clampf(pitch, deg_to_rad(MIN_PITCH_DEG), deg_to_rad(MAX_PITCH_DEG))
	camera.current = true
	_place_camera()

func _ready() -> void:
	get_tree().paused = true
	_build_ui()
	get_viewport().size_changed.connect(_layout)

func focus_point() -> Vector3:
	return target.get_kart_position() + Vector3.UP * FOCUS_LIFT

func pitch_deg() -> float:
	return rad_to_deg(pitch)

## Drag in screen pixels: x turns around the car, y tilts (drag down = look from higher up).
func orbit(drag_px: Vector2) -> void:
	yaw -= deg_to_rad(drag_px.x * ORBIT_DEG_PER_PX)
	pitch = clampf(pitch + deg_to_rad(drag_px.y * ORBIT_DEG_PER_PX), deg_to_rad(MIN_PITCH_DEG), deg_to_rad(MAX_PITCH_DEG))
	_place_camera()

## factor < 1 moves in, > 1 moves out.
func zoom(factor: float) -> void:
	distance = clampf(distance * factor, MIN_DISTANCE, MAX_DISTANCE)
	_place_camera()
	_update_dof()

func _place_camera() -> void:
	if camera == null or target == null:
		return
	var focus := focus_point()
	var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var pos := focus + dir * distance
	var space := camera.get_world_3d().direct_space_state if camera.is_inside_tree() else null
	if space != null:
		# Walls and props between car and lens pull the lens in (like the chase cam's spring arm).
		var q := PhysicsRayQueryParameters3D.create(focus, pos, WORLD_MASK)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			pos = (hit["position"] as Vector3) - dir * GROUND_CLEARANCE
		# Never below the ground under the lens (slopes, kerbs).
		var down := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * RAY_HEADROOM, pos - Vector3.UP * RAY_HEADROOM, WORLD_MASK)
		var ground := space.intersect_ray(down)
		if not ground.is_empty():
			pos.y = maxf(pos.y, (ground["position"] as Vector3).y + GROUND_CLEARANCE)
	camera.global_position = pos
	camera.look_at(focus, Vector3.UP)

# ---------------------------------------------------------------- overlay

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "PhotoRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var panel := PanelContainer.new()
	panel.name = "PhotoPanel"
	panel.theme_type_variation = "CardPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(panel)
	overlay = panel
	var col := VBoxContainer.new()
	panel.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	var ev_label := Label.new()
	ev_label.text = "Exposure"
	ev_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(ev_label)
	var ev := UiKit.slider(EV_MIN, EV_MAX, EV_STEP, 0.0, set_exposure)
	ev.name = "PhotoExposure"
	ev.focus_mode = Control.FOCUS_NONE
	top.add_child(ev)
	var dof_label := Label.new()
	dof_label.text = "Depth of field"
	dof_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(dof_label)
	var dof := UiKit.check(false, set_dof)
	dof.name = "PhotoDof"
	dof.focus_mode = Control.FOCUS_NONE
	top.add_child(dof)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	_small(UiKit.button(row, "Hide", func() -> void: overlay.visible = false, "PhotoHide"))
	_small(UiKit.button(row, "Capture", capture, "PhotoCapture", "PrimaryButton"))
	_small(UiKit.button(row, "Exit", exit, "PhotoExit"))
	_toast = Label.new()
	_toast.name = "PhotoToast"
	_toast.theme_type_variation = "CaptionLabel"
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_root.add_child(_toast)
	_layout.call_deferred()

func _small(b: Button) -> void:
	b.custom_minimum_size = BUTTON_SIZE
	b.focus_mode = Control.FOCUS_NONE

## Panel at the bottom centre, toast at the top, both inside the display safe area.
func _layout() -> void:
	if overlay == null or not is_inside_tree():
		return
	var vp := _root.get_viewport_rect().size
	var safe := TouchControls.safe_rect(vp)
	overlay.reset_size()
	var sz := overlay.get_combined_minimum_size()
	overlay.position = Vector2(safe.position.x + (safe.size.x - sz.x) * 0.5, safe.end.y - MARGIN - sz.y)
	_toast.size = Vector2(safe.size.x - MARGIN * 2.0, 0.0)
	_toast.position = Vector2(safe.position.x + MARGIN, safe.position.y + MARGIN)

func set_exposure(ev: float) -> void:
	_attrs.exposure_multiplier = pow(2.0, ev)

func set_dof(on: bool) -> void:
	_attrs.dof_blur_far_enabled = on
	_attrs.dof_blur_near_enabled = on
	_update_dof()
	_dof_antialiasing(on)

## The Mobile renderer's depth of field reads an unresolved depth buffer under MSAA and then blurs
## the whole frame (checked on lavapipe, DECISIONS.md): while DoF is on, MSAA is off and FXAA
## smooths edges instead; the player's own settings come back with DoF off or on Exit.
func _dof_antialiasing(on: bool) -> void:
	var vp := camera.get_viewport() if camera != null and camera.is_inside_tree() else null
	if vp == null:
		return
	if on and _saved_msaa < 0:
		_saved_msaa = vp.msaa_3d
		_saved_ssaa = vp.screen_space_aa
		if vp.msaa_3d != Viewport.MSAA_DISABLED:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	elif not on and _saved_msaa >= 0:
		vp.msaa_3d = _saved_msaa as Viewport.MSAA
		vp.screen_space_aa = _saved_ssaa as Viewport.ScreenSpaceAA
		_saved_msaa = -1

func _update_dof() -> void:
	if _attrs == null:
		return
	_attrs.dof_blur_far_distance = distance + DOF_FAR_BEHIND
	_attrs.dof_blur_far_transition = DOF_FAR_TRANSITION
	_attrs.dof_blur_near_distance = maxf(0.0, distance - DOF_NEAR_AHEAD)
	_attrs.dof_blur_near_transition = DOF_NEAR_TRANSITION
	_attrs.dof_blur_amount = DOF_AMOUNT

func toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_left = TOAST_S

func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast.visible = false

# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if _closing:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		exit()
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
			_begin_press(t.position)
		else:
			_touches.erase(t.index)
			if _touches.is_empty():
				_end_press()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		var old: Vector2 = _touches.get(d.index, d.position - d.relative)
		_touches[d.index] = d.position
		_press_moved += d.relative.length()
		if _touches.size() == 1:
			orbit(d.relative)
		elif _touches.size() >= 2:
			var other: Vector2 = Vector2.ZERO
			for i: int in _touches:
				if i != d.index:
					other = _touches[i]
					break
			var before := old.distance_to(other)
			var after := d.position.distance_to(other)
			if before > 0.0 and after > 0.0:
				zoom(before / after)  # fingers apart = closer
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP and b.pressed:
			zoom(1.0 / WHEEL_STEP)
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN and b.pressed:
			zoom(WHEEL_STEP)
		elif b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_begin_press(b.position)
			else:
				_end_press()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		var m := event as InputEventMouseMotion
		if m.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_press_moved += m.relative.length()
			orbit(m.relative)
			get_viewport().set_input_as_handled()

func _begin_press(at: Vector2) -> void:
	if _pressing:
		return
	_pressing = true
	_press_at = at
	_press_moved = 0.0

## A tap (no real drag) brings a hidden overlay back.
func _end_press() -> void:
	if not _pressing:
		return
	_pressing = false
	if _press_moved < TAP_SLOP_PX and not overlay.visible:
		overlay.visible = true

# ---------------------------------------------------------------- capture

## Save the 3D view (no overlay, no HUD) as user://photos/torque_riot_<timestamp>.png.
func capture() -> void:
	if _capturing:
		return
	_capturing = true
	var overlay_was := overlay.visible
	overlay.visible = false
	_toast.visible = false
	var img := await _grab_frame()
	overlay.visible = overlay_was
	_capturing = false
	var path := save_photo(img)
	if path.is_empty():
		toast("Could not save the photo")
		return
	var shown := path
	var public := _copy_to_pictures(img, path.get_file())
	last_saved_path = path
	last_public_path = public
	if not public.is_empty():
		shown = public
	toast("Saved " + shown)
	captured.emit(path)

func _grab_frame() -> Image:
	await get_tree().process_frame  # the overlay-free frame gets drawn
	if DisplayServer.get_name() == "headless":
		# Headless servers and tests have no renderer to read back: save a blank frame of the
		# viewport's size so the save path still runs (real pixels: screenshots/photo_mode.png).
		var sz := Vector2i(get_viewport().get_visible_rect().size)
		return Image.create_empty(maxi(sz.x, 1), maxi(sz.y, 1), false, Image.FORMAT_RGB8)
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()

static func photo_name() -> String:
	var t := Time.get_datetime_dict_from_system()
	return "%s%04d%02d%02d_%02d%02d%02d_%03d.png" % [FILE_PREFIX, t["year"], t["month"], t["day"],
		t["hour"], t["minute"], t["second"], Time.get_ticks_msec() % 1000]

## Returns the user:// path, or "" when the image could not be written.
static func save_photo(img: Image) -> String:
	if img == null or img.is_empty():
		return ""
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PHOTO_DIR))
	var path := PHOTO_DIR.path_join(photo_name())
	return path if img.save_png(path) == OK else ""

## Android 11+ lets an app create its own files in the shared Pictures folder without a storage
## permission; older versions refuse, and then the photo stays in user:// only (DECISIONS.md).
static func _copy_to_pictures(img: Image, file_name: String) -> String:
	if OS.get_name() != "Android":
		return ""
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if dir.is_empty():
		return ""
	dir = dir.path_join("TorqueRiot")
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		return ""
	var out := dir.path_join(file_name)
	return out if img.save_png(out) == OK else ""

# ---------------------------------------------------------------- exit

## Chase camera back, HUD back (the Hud listens to `exited`), match running again.
func exit() -> void:
	if _closing:
		return
	_closing = true
	_dof_antialiasing(false)
	if camera != null:
		camera.current = false
		camera.queue_free()
	if _prev_camera != null and is_instance_valid(_prev_camera):
		_prev_camera.current = true
	get_tree().paused = false
	exited.emit()
	queue_free()
