extends Screen
## Settings (SPEC §8.2, §9): Graphics (preset + advanced, render scale, FPS cap, benchmark),
## Audio (bus volumes), Controls (touch layout editor, opacity, left-handed, key list) and
## Accessibility (crew palette, UI scale, shake/flash, captions, hold/toggle, reduced motion).
## Everything saves to user://settings.cfg as it changes. Also opened over a match (overlay).

const TABS: PackedStringArray = ["Graphics", "Audio", "Controls", "Accessibility", "Updates"]
const UPDATE_DIALOG := "res://src/ui/update_dialog.tscn"
const PRESETS: PackedStringArray = ["LOW", "MEDIUM", "HIGH", "ULTRA"]
const FPS_CAPS: Array[int] = [30, 60, 90, 120, 144, 165, 0]  ## 0 = the display's top refresh rate (1.0.25: 144/165)
const BENCHMARK := "res://src/main/benchmark.tscn"
const LAYOUT_EDITOR := "res://src/ui/touch_layout_editor.tscn"
const REPORT_BOX_MIN := Vector2(0, 360)  ## Show phone report: room for every line (scrolls beyond)
## Advanced graphics toggles: preset field -> label.
const ADVANCED := {
	"moon_shadows": "Moon shadows", "headlight_shadows": "Own headlight shadows",
	"rival_headlights": "Rival headlights", "floodlight_shadows": "Floodlight shadows",
	"glow": "Glow", "light_cones": "Light shafts", "fog_cards": "Ground mist",
	"reflection_probes": "Reflections", "blob_shadows": "Kart blob shadows",
	"camera_rain": "Rain on the lens", "speed_lines": "Speed lines"}
const BUS_LABELS := {"Master": "Master", "Music": "Music", "SFX": "Effects", "UI": "Menus",
	"Announcer": "Announcer", "Ambience": "Ambience"}

var tab: String = "Graphics"
var content: VBoxContainer
var tab_buttons: Dictionary = {}

func _init() -> void:
	title_text = "Settings"
	back_target = MENU

func build() -> void:
	var bar := UiKit.hbox(body)
	bar.name = "Tabs"
	for t in TABS:
		var b := Button.new()
		b.name = "Tab_" + t
		b.text = t
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(200, 60)
		b.pressed.connect(func() -> void:
			Audio.play_ui("ui_confirm")
			show_tab(t))
		bar.add_child(b)
		tab_buttons[t] = b
	content = VBoxContainer.new()
	content.name = "Content"
	body.add_child(content)
	show_tab(tab, false)

func show_tab(t: String, focus: bool = true) -> void:
	tab = t
	for k: String in tab_buttons:
		(tab_buttons[k] as Button).set_pressed_no_signal(k == t)
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	match t:
		"Graphics": _graphics()
		"Audio": _audio()
		"Controls": _controls()
		"Accessibility": _access()
		"Updates": _updates()
	if focus:
		refocus(tab_buttons[t])

# ---------------------------------------------------------------- tabs

func _graphics() -> void:
	var gs := GraphicsSettings
	var offered := gs.available_presets()  # CINEMATIC only in the cinematic build (0.14.4)
	var preset := UiKit.options(offered, offered.find(gs.preset_name), func(i: int) -> void:
		gs.set_preset(offered[i])
		show_tab("Graphics", false))
	preset.name = "Preset"
	UiKit.row(content, "Quality preset%s" % (" (customised)" if not gs.overrides.is_empty() else ""), preset)
	UiKit.label(content, "LOW for long battery life, MEDIUM for 60 fps, HIGH for 120 fps, ULTRA and RTX UNLOCKED run at your display's full refresh rate (RTX UNLOCKED: every effect at maximum).",
		"", "DimLabel")
	var cur := gs.current
	var rs := UiKit.slider(0.5, 1.0, 0.05, cur.render_scale, func(v: float) -> void: gs.set_override("render_scale", v))
	rs.name = "RenderScale"
	UiKit.row(content, "Render scale", rs)
	var caps: PackedStringArray = []
	for c in FPS_CAPS:
		caps.append("Max (display)" if c == 0 else "%d fps" % c)
	var fps := UiKit.options(caps, FPS_CAPS.find(cur.fps_cap), func(i: int) -> void: gs.set_override("fps_cap", FPS_CAPS[i]))
	fps.name = "FpsCap"
	UiKit.row(content, "Frame rate cap", fps)
	var heat := UiKit.check(bool(Prefs.get_value("access", "heat_guard")), func(on: bool) -> void:
		Prefs.set_value("access", "heat_guard", on))
	heat.name = "HeatGuard"
	UiKit.row(content, "Heat guard", heat)
	UiKit.label(content, "When the phone gets hot, lower the frame rate (90, then 60) until it cools down.",
		"HeatGuardHint", "DimLabel")
	var show := UiKit.check(bool(Prefs.get_value("access", "show_fps")), func(on: bool) -> void:
		Prefs.set_value("access", "show_fps", on))
	show.name = "ShowFps"
	UiKit.row(content, "Show FPS counter", show)
	var ps := UiKit.slider(0.25, 1.5, 0.25, cur.particle_scale, func(v: float) -> void: gs.set_override("particle_scale", v))
	ps.name = "Particles"
	UiKit.row(content, "Particles", ps)
	UiKit.label(content, "Advanced", "", "SectionLabel")
	for field: String in ADVANCED:
		var f := field
		var c := UiKit.check(bool(cur.get(f)), func(on: bool) -> void: gs.set_override(f, on))
		c.name = "Adv_" + f
		UiKit.row(content, ADVANCED[f], c)
	if not overlay:
		var bench := UiKit.button(content, "Run benchmark (60 s, this preset)", func() -> void: UiKit.go(self, BENCHMARK), "Benchmark")
		bench.custom_minimum_size.x = 420
	_phone_report()

## PHONE-REPORT (post-1.0): copy a short diagnostics text for the developer (clipboard only,
## nothing is sent), and Show it in a read-only box so it can be screenshotted too.
func _phone_report() -> void:
	UiKit.label(content, "Phone report", "", "SectionLabel")
	var status := UiKit.label(content, "Device, GPU, frame rate and settings as text — no name, nothing sent.",
		"ReportStatus", "DimLabel")
	var box := TextEdit.new()
	box.name = "ReportText"
	box.editable = false
	box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.custom_minimum_size = REPORT_BOX_MIN
	box.visible = false
	var copy := UiKit.button(content, "Copy phone report", func() -> void:
		box.text = PhoneReport.copy_to_clipboard()
		status.text = PhoneReport.COPIED_TEXT, "CopyReport", "PrimaryButton")
	copy.custom_minimum_size.x = 420
	var show := UiKit.check(false, func(on: bool) -> void:
		if on:
			box.text = PhoneReport.build(PhoneReport.collect())
		box.visible = on)
	show.name = "ShowReport"
	UiKit.row(content, "Show the report", show)
	content.add_child(box)

func _audio() -> void:
	for bus: String in BUS_LABELS:
		var b := bus
		var s := UiKit.slider(0.0, 1.0, 0.05, float(Prefs.get_value("audio", b)), func(v: float) -> void:
			Prefs.set_value("audio", b, v))
		s.name = "Vol_" + b
		UiKit.row(content, BUS_LABELS[b], s)

func _controls() -> void:
	var edit := UiKit.button(content, "Edit touch layout", open_layout_editor, "EditLayout", "PrimaryButton")
	edit.custom_minimum_size.x = 360
	var op := UiKit.slider(0.2, 1.0, 0.05, float(Prefs.get_value("touch", "opacity")), func(v: float) -> void:
		Prefs.set_value("touch", "opacity", v))
	op.name = "TouchOpacity"
	UiKit.row(content, "Button opacity", op)
	var lh := UiKit.check(bool(Prefs.get_value("touch", "left_handed")), func(on: bool) -> void:
		Prefs.set_value("touch", "left_handed", on))
	lh.name = "LeftHanded"
	UiKit.row(content, "Left-handed (stick on the right)", lh)
	var gas := UiKit.check(bool(Prefs.get_value("access", "auto_throttle")), func(on: bool) -> void:
		Prefs.set_value("access", "auto_throttle", on))
	gas.name = "AutoThrottle"
	UiKit.row(content, "REDLINE: accelerate automatically", gas)
	_tilt_controls()
	var views := UiKit.options(PackedStringArray(["Chase", "Far chase", "Hood"]),
		KartCamera.VIEWS.find(str(Prefs.get_value("access", "camera_view"))), func(i: int) -> void:
			Prefs.set_value("access", "camera_view", KartCamera.VIEWS[i]))
	views.name = "CameraView"
	UiKit.row(content, "Camera (C / Back in a match)", views)
	var reset := UiKit.button(content, "Reset touch layout", func() -> void:
		Prefs.reset_section("touch")
		show_tab("Controls"), "ResetLayout")
	reset.custom_minimum_size.x = 360
	UiKit.label(content, "Keyboard / gamepad", "", "SectionLabel")
	for action: String in Controls.ACTIONS:
		UiKit.label(content, "%s — %s" % [action.replace("_", " ").capitalize(), _keys_for(action)], "", "DimLabel")

## Steering Stick / Tilt (post-1.0): tilt sensitivity and Calibrate (current roll = straight).
func _tilt_controls() -> void:
	var t := TiltSteer.TUNING
	var tilt_on := str(Prefs.get_value("access", "steering")) == "tilt"
	var sens := UiKit.slider(t.sensitivity_min, t.sensitivity_max, t.sensitivity_step,
		float(Prefs.get_value("access", "tilt_sensitivity")), func(v: float) -> void:
			Prefs.set_value("access", "tilt_sensitivity", v))
	sens.name = "TiltSensitivity"
	var cal := Button.new()
	cal.name = "TiltCalibrate"
	cal.text = "Calibrate (hold the phone as you play, tap)"
	cal.custom_minimum_size = UiKit.BUTTON_MIN
	cal.pressed.connect(func() -> void:
		Audio.play_ui("ui_confirm")
		Prefs.set_value("access", "tilt_neutral", TiltSteer.new().current_roll_deg()))
	var enable := func(on: bool) -> void:
		sens.editable = on
		cal.disabled = not on
	var mode := UiKit.options(PackedStringArray(["Stick", "Tilt"]), 1 if tilt_on else 0, func(i: int) -> void:
		Prefs.set_value("access", "steering", "tilt" if i == 1 else "stick")
		enable.call(i == 1))
	mode.name = "Steering"
	UiKit.row(content, "Steering", mode)
	UiKit.row(content, "Tilt sensitivity", sens)
	UiKit.row(content, "Tilt centre", cal)
	UiKit.label(content, "Tilt: turn the phone like a wheel to steer; the stick only drives and brakes.",
		"TiltHint", "DimLabel")
	enable.call(tilt_on)

func _access() -> void:
	var pal := UiKit.options(Prefs.PALETTES.display_names, Prefs.PALETTES.names.find(str(Prefs.get_value("access", "palette"))),
		func(i: int) -> void: Prefs.set_value("access", "palette", Prefs.PALETTES.names[i]))
	pal.name = "Palette"
	UiKit.row(content, "Crew colours", pal)
	var scale := UiKit.slider(0.8, 1.4, 0.05, float(Prefs.get_value("access", "ui_scale")), func(v: float) -> void:
		Prefs.set_value("access", "ui_scale", v))
	scale.name = "UiScale"
	UiKit.row(content, "UI scale", scale)
	var shake := UiKit.slider(0.0, 1.0, 0.1, Prefs.shake_scale(), func(v: float) -> void: Prefs.set_value("access", "shake", v))
	shake.name = "Shake"
	UiKit.row(content, "Screen shake", shake)
	var flash := UiKit.slider(0.0, 1.0, 0.1, Prefs.flash_scale(), func(v: float) -> void: Prefs.set_value("access", "flash", v))
	flash.name = "Flash"
	UiKit.row(content, "Explosion flashes", flash)
	var hap := UiKit.slider(0.0, 1.0, 0.25, Prefs.haptics_scale(), func(v: float) -> void: Prefs.set_value("access", "haptics", v))
	hap.name = "Haptics"
	UiKit.row(content, "Vibration", hap)
	var ch := UiKit.check(bool(Prefs.get_value("access", "crosshair")), func(on: bool) -> void:
		Prefs.set_value("access", "crosshair", on))
	ch.name = "Crosshair"
	UiKit.row(content, "Crosshair", ch)
	var cap := UiKit.check(Prefs.captions_on(), func(on: bool) -> void: Prefs.set_value("access", "captions", on))
	cap.name = "Captions"
	UiKit.row(content, "Announcer captions", cap)
	var modes: PackedStringArray = ["Hold", "Toggle"]
	var drift := UiKit.options(modes, 1 if bool(Prefs.get_value("access", "drift_toggle")) else 0, func(i: int) -> void:
		Prefs.set_value("access", "drift_toggle", i == 1))
	drift.name = "DriftMode"
	UiKit.row(content, "Drift button", drift)
	var rear := UiKit.options(modes, 1 if bool(Prefs.get_value("access", "rear_toggle")) else 0, func(i: int) -> void:
		Prefs.set_value("access", "rear_toggle", i == 1))
	rear.name = "RearMode"
	UiKit.row(content, "Rear button", rear)
	var rm := UiKit.check(Prefs.reduced_motion(), func(on: bool) -> void: Prefs.set_value("access", "reduced_motion", on))
	rm.name = "ReducedMotion"
	UiKit.row(content, "Reduced motion (menus fade only)", rm)

# ---------------------------------------------------------------- helpers

func open_layout_editor() -> void:
	if overlay:
		var ed: Screen = load(LAYOUT_EDITOR).instantiate()
		ed.overlay = true
		get_parent().add_child.call_deferred(ed)
	else:
		UiKit.go(self, LAYOUT_EDITOR)

static func _keys_for(action: String) -> String:
	var names: PackedStringArray = []
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			names.append(OS.get_keycode_string((ev as InputEventKey).physical_keycode))
		elif ev is InputEventJoypadButton:
			names.append("Pad %d" % (ev as InputEventJoypadButton).button_index)
	return ", ".join(names)

## Updates (0.12.3): this build's version, check now, and the launch check toggle.
func _updates() -> void:
	UiKit.label(content, "This build: Torque Riot %s" % Updater.local_version(), "ThisVersion")
	var on := UiKit.check(bool(Prefs.get_value("profile", "update_check")), func(v: bool) -> void:
		Prefs.set_value("profile", "update_check", v))
	on.name = "CheckOnLaunch"
	UiKit.row(content, "Check for updates when the game starts", on)
	var status := UiKit.label(content, "New builds come from the game's GitHub releases.", "UpdateStatus", "DimLabel")
	var btn := UiKit.button(content, "Check for updates", func() -> void: pass, "CheckUpdates", "PrimaryButton")
	btn.pressed.connect(func() -> void:
		status.text = "Checking…"
		btn.disabled = true
		var up := Updater.new()
		add_child(up)
		up.checked.connect(func(info: Dictionary) -> void:
			btn.disabled = false
			up.queue_free()
			status.text = Updater.status_text(info)
			if info.has("version"):
				var d: Screen = load(UPDATE_DIALOG).instantiate()
				d.set("info", info)
				add_child(d))
		up.check())
	btn.custom_minimum_size.x = 420
